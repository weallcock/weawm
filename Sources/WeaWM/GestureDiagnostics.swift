#if DEBUG || WEAWM_DIAGNOSTICS
import Foundation
import OSLog
import WeaWMCore

/// File writes run off the event-tap/main thread. Both pending work and disk
/// usage are bounded. Only marked harness events and lifecycle state are traced.
final class GestureDiagnostics: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.allcock.WeaWM.gesture-diagnostics", qos: .utility)
    private let probeQueue = DispatchQueue(label: "com.allcock.WeaWM.main-delay", qos: .utility)
    private var sampler: PauseSampler?
    private var probeTimer: DispatchSourceTimer?
    private var probePendingAt: Double? // Accessed only by probeQueue.
    private var probeLastNotice = -Double.infinity // Accessed only by probeQueue.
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
        if let path = environment["WEAWM_PAUSE_SAMPLES"], !path.isEmpty {
            sampler = PauseSampler(directory: URL(fileURLWithPath: path)) { [weak self] stage in self?.record(nil, stage) }
            record(nil, "sampling-enabled threshold_ms=250 cooldown_s=60 slots=3 bytes_per_slot=2097152")
        }
        startMainQueueProbe()
        if sampler != nil, environment["WEAWM_VALIDATE_PAUSE_SAMPLER"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                self?.record(nil, "validation-pause begin duration_s=2")
                Thread.sleep(forTimeInterval: 2)
                self?.record(nil, "validation-pause end")
            }
        }
    }

    func measure<T>(_ gesture: UInt32?, _ stage: String, _ operation: () throws -> T) rethrows -> T {
        let started = ProcessInfo.processInfo.systemUptime
        record(gesture, "stage-begin name=\(stage)")
        defer { record(gesture, "stage-end name=\(stage) elapsed=\(ProcessInfo.processInfo.systemUptime - started)") }
        return try operation()
    }

    private func startMainQueueProbe() {
        let timer = DispatchSource.makeTimerSource(queue: probeQueue)
        timer.schedule(deadline: .now() + .milliseconds(250), repeating: .milliseconds(250), leeway: .milliseconds(25))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let now = ProcessInfo.processInfo.systemUptime
            if let pending = self.probePendingAt {
                self.sampler?.consider(now: now, stalledSince: pending)
                if now - pending >= 0.25, now - self.probeLastNotice >= 1 {
                    self.probeLastNotice = now
                    self.record(nil, "main-unresponsive elapsed=\(now - pending)")
                }
                return // At most one outstanding main-queue probe.
            }
            self.probePendingAt = now
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let elapsed = ProcessInfo.processInfo.systemUptime - now
                if elapsed >= 0.05 { self.record(nil, "main-queue-delay elapsed=\(elapsed)") }
                self.probeQueue.async { [weak self] in self?.probePendingAt = nil }
            }
        }
        probeTimer = timer
        timer.resume()
    }

    deinit { probeTimer?.cancel() }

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
#endif

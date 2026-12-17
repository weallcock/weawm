#if DEBUG || WEAWM_DIAGNOSTICS
import Foundation
import Darwin
import WeaWMCore

/// All sampling/pipe/file work is independent of the main and event-tap queues.
final class PauseSampler: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.allcock.WeaWM.pause-sampler", qos: .userInitiated)
    private let lock = NSLock()
    private var gate = PauseSamplingGate()
    private var nextSlot = 0
    private let directory: URL
    private let log: @Sendable (String) -> Void

    init(directory: URL, log: @escaping @Sendable (String) -> Void) {
        self.directory = directory
        self.log = log
    }

    func consider(now: Double, stalledSince: Double) {
        lock.lock()
        guard gate.claim(now: now, stalledSince: stalledSince) else { lock.unlock(); return }
        let slot = nextSlot
        nextSlot = (nextSlot + 1) % 3
        lock.unlock()
        queue.async { [self] in capture(slot: slot, stalledSince: stalledSince) }
    }

    private func capture(slot: Int, stalledSince: Double) {
        defer { lock.lock(); gate.finish(); lock.unlock() }
        let file = directory.appendingPathComponent("pause-\(slot).txt")
        let pid = ProcessInfo.processInfo.processIdentifier
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sample")
        process.arguments = [String(pid), "1", "10", "-file", "/dev/stdout"]
        process.standardOutput = pipe
        process.standardError = pipe
        var buffer = PauseSampleBuffer()
        let started = ProcessInfo.processInfo.systemUptime
        let header = "WeaWM pause sample pid=\(pid) slot=\(slot) time=\(Date().timeIntervalSince1970) uptime=\(started) stalled_since=\(stalledSince)\n"
        buffer.append(Data(header.utf8))
        log("sample-start slot=\(slot) pid=\(pid) stalled_since=\(stalledSince) file=\(file.lastPathComponent)")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try process.run()
            try pipe.fileHandleForWriting.close()
            let watchdog = DispatchWorkItem { [log] in
                if process.isRunning {
                    log("sample-timeout slot=\(slot); terminating sampler")
                    process.terminate()
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) {
                        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                    }
                }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 8, execute: watchdog)
            defer { watchdog.cancel() }
            do {
                while let chunk = try pipe.fileHandleForReading.read(upToCount: 65536), !chunk.isEmpty {
                    buffer.append(chunk) // Drain even after the retained buffer is full.
                }
            } catch {
                if process.isRunning { process.terminate() }
                process.waitUntilExit() // Watchdog remains armed until the child is reaped.
                throw error
            }
            process.waitUntilExit()
            try PrivateFile.create(at: file, contents: buffer.data).close()
            log("sample-finish slot=\(slot) exit=\(process.terminationStatus) bytes=\(buffer.data.count) truncated=\(buffer.truncated) elapsed=\(ProcessInfo.processInfo.systemUptime - started)")
        } catch {
            log("sample-error slot=\(slot) error=\(error)")
        }
        try? pipe.fileHandleForReading.close()
    }
}
#endif

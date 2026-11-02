import Foundation

public struct PauseSamplingGate: Sendable {
    public private(set) var isRunning = false
    private var lastStarted = -Double.infinity
    private var lastStall: Double?
    public init() {}
    public mutating func claim(now: Double, stalledSince: Double) -> Bool {
        guard !isRunning, now - stalledSince >= 0.25,
              now - lastStarted >= 60, lastStall != stalledSince else { return false }
        isRunning = true
        lastStarted = now
        lastStall = stalledSince
        return true
    }
    public mutating func finish() { isRunning = false }
}

public struct PauseSampleBuffer: Sendable {
    public private(set) var data = Data()
    public private(set) var truncated = false
    public let limit: Int
    public init(limit: Int = 2 * 1024 * 1024) { precondition(limit > 0); self.limit = limit }
    public mutating func append(_ chunk: Data) {
        let remaining = limit - data.count
        data.append(chunk.prefix(remaining))
        if chunk.count > remaining { truncated = true }
    }
}

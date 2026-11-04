public enum PlacementTestPacing: String, Sendable {
    case paced, stress
    public var keyIntervalMilliseconds: UInt64 { self == .paced ? 35 : 0 }
    public var settlingMilliseconds: UInt64 { self == .paced ? 250 : 0 }
    public func idleMilliseconds(randomValue: UInt64) -> UInt64 {
        self == .paced ? 1500 + randomValue % 1001 : 0
    }
}

public struct PlacementTestTiming: Sendable {
    public let keyIntervalMilliseconds: UInt64
    public let settlingMilliseconds: UInt64
    public let idleRange: ClosedRange<UInt64>
    public var hasPacing: Bool { keyIntervalMilliseconds > 0 || settlingMilliseconds > 0 || idleRange.upperBound > 0 }

    public init(mode: PlacementTestPacing = .paced, keyDelay: UInt64? = nil, settling: UInt64? = nil, idle: ClosedRange<UInt64>? = nil) {
        keyIntervalMilliseconds = keyDelay ?? mode.keyIntervalMilliseconds
        settlingMilliseconds = settling ?? mode.settlingMilliseconds
        idleRange = idle ?? (mode == .paced ? 1500...2500 : 0...0)
    }
    public func idleMilliseconds(randomValue: UInt64) -> UInt64 {
        idleRange.lowerBound + randomValue % (idleRange.upperBound - idleRange.lowerBound + 1)
    }
    /// CLI durations are milliseconds, capped at one hour to avoid sleep overflow.
    public static func parseIdle(_ text: String) -> ClosedRange<UInt64>? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), let low = UInt64(parts[0]), low <= 3_600_000 else { return nil }
        let high: UInt64
        if parts.count == 2 {
            guard let value = UInt64(parts[1]), value >= low, value <= 3_600_000 else { return nil }
            high = value
        } else { high = low }
        return low...high
    }
}

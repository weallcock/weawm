/// Owns targets synchronously while UI and window effects wait for the main queue.
/// Each batch retains its own target; releasing one gesture cannot clear another.
public struct DeferredInputEffects<Target> {
    public struct Batch {
        public let result: InputResult
        public let target: Target?
        fileprivate let generation: UInt64
    }

    public var target: Target?
    private var generation: UInt64 = 0

    public init() {}

    public mutating func prepare(_ result: InputResult) -> Batch {
        if result.decision == .resetAndPassThrough { invalidate() }
        let batch = Batch(result: result, target: target, generation: generation)
        if result.effects.contains(.releaseTarget) { target = nil }
        return batch
    }

    /// Discard queued work after tap resets, configuration changes, or shutdown.
    public mutating func invalidate() {
        generation &+= 1
        target = nil
    }

    public func isCurrent(_ batch: Batch) -> Bool { batch.generation == generation }
}

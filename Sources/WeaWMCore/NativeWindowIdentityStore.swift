/// A PID alone can be reused. The kernel process birth time scopes native
/// element equality to the lifetime of the application that supplied it.
public struct WindowProcessIdentity: Hashable, Sendable {
    public let pid: Int32
    public let startedSeconds: UInt64
    public let startedMicroseconds: UInt64
    public init(pid: Int32, startedSeconds: UInt64, startedMicroseconds: UInt64) {
        self.pid = pid; self.startedSeconds = startedSeconds; self.startedMicroseconds = startedMicroseconds
    }
}

public enum WindowIdentityError: Error { case capacityReached, tokenExhausted }

/// Tokens are local, monotonic identities, never hashes or rectangle matches.
/// The adapter supplies native element equality (CFEqual for AXUIElement).
public struct NativeWindowIdentityStore<Element> {
    private struct Entry { let element: Element; let id: WindowID }
    private var entries: [WindowProcessIdentity: [Entry]] = [:]
    private var nextToken: UInt = 1
    private let capacity: Int
    public init(capacity: Int = 4096) { precondition(capacity > 0); self.capacity = capacity }
    public var processes: [WindowProcessIdentity] { Array(entries.keys) }
    public var count: Int { entries.values.reduce(0) { $0 + $1.count } }

    public mutating func resolve(_ element: Element, process: WindowProcessIdentity,
                                areEqual: (Element, Element) -> Bool) throws -> (id: WindowID, isNew: Bool) {
        if let found = entries[process]?.first(where: { areEqual($0.element, element) }) { return (found.id, false) }
        guard count < capacity else { throw WindowIdentityError.capacityReached }
        guard nextToken != 0 else { throw WindowIdentityError.tokenExhausted }
        let id = WindowID(pid: process.pid, token: nextToken)
        nextToken &+= 1
        entries[process, default: []].append(Entry(element: element, id: id))
        return (id, true)
    }
    public func contains(_ id: WindowID) -> Bool { entries.values.contains { $0.contains { $0.id == id } } }
    @discardableResult public mutating func remove(_ id: WindowID) -> Bool {
        guard let process = entries.first(where: { $0.value.contains { $0.id == id } })?.key else { return false }
        entries[process]?.removeAll { $0.id == id }
        if entries[process]?.isEmpty == true { entries[process] = nil }
        return true
    }
    public mutating func retire(_ process: WindowProcessIdentity) -> [WindowID] {
        (entries.removeValue(forKey: process) ?? []).map(\.id)
    }
    public mutating func retireOtherGenerations(than process: WindowProcessIdentity) -> [WindowID] {
        processes.filter { $0.pid == process.pid && $0 != process }.flatMap { retire($0) }
    }
}

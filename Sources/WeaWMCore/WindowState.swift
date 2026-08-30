import Foundation

public struct WindowID: Hashable, Sendable { public let pid: Int32; public let token: UInt; public init(pid: Int32, token: UInt) { self.pid = pid; self.token = token } }
public struct FocusState: Equatable, Sendable { public let restoreFrame: WMRect; public let displayID: UInt32; public init(restoreFrame: WMRect, displayID: UInt32) { self.restoreFrame = restoreFrame; self.displayID = displayID } }
public enum FocusAction: Equatable, Sendable { case expand(FocusState), restore(FocusState) }
public enum FrameMutationOrder: Equatable, Sendable { case positionThenSize, sizeThenPosition }

public enum PlacementFramePolicy {
    public static let mutationOrder = FrameMutationOrder.positionThenSize
    public static let maximumAttempts = 2
}

public enum FocusFramePolicy {
    public static func mutationOrder(for action: FocusAction) -> FrameMutationOrder {
        switch action {
        case .expand: return .positionThenSize
        case .restore: return .sizeThenPosition
        }
    }
}

public struct WindowStateStore: Sendable {
    private var undo: [WindowID: WMRect] = [:]
    private var focus: [WindowID: FocusState] = [:]
    public init() {}
    public mutating func recordPlacement(for id: WindowID, previous: WMRect) { undo[id] = previous; focus[id] = nil }
    public func undoFrame(for id: WindowID) -> WMRect? { undo[id] }
    public mutating func beginFocus(for id: WindowID, frame: WMRect, displayID: UInt32) { if focus[id] == nil { focus[id] = .init(restoreFrame: frame, displayID: displayID) } }
    public mutating func takeFocusRestore(for id: WindowID) -> FocusState? { focus.removeValue(forKey: id) }
    public mutating func toggleFocus(for id: WindowID, currentFrame: WMRect, displayID: UInt32) -> FocusAction {
        if let saved = focus.removeValue(forKey: id) { return .restore(saved) }
        focus[id] = .init(restoreFrame: currentFrame, displayID: displayID)
        return .expand(.init(restoreFrame: currentFrame, displayID: displayID))
    }
    public func preparedFocusAction(for id: WindowID, currentFrame: WMRect, displayID: UInt32) -> FocusAction {
        focus[id].map(FocusAction.restore) ?? .expand(.init(restoreFrame: currentFrame, displayID: displayID))
    }
    public mutating func commitFocusAction(_ action: FocusAction, for id: WindowID) {
        switch action { case .expand(let saved): focus[id] = saved; case .restore: focus[id] = nil }
    }
    public func focusState(for id: WindowID) -> FocusState? { focus[id] }
    public mutating func remove(_ id: WindowID) { undo[id] = nil; focus[id] = nil }
}

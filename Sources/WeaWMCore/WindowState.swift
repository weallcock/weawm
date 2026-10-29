import Foundation

public struct WindowID: Hashable, Sendable { public let pid: Int32; public let token: UInt; public init(pid: Int32, token: UInt) { self.pid = pid; self.token = token } }
public struct FocusState: Equatable, Sendable { public let restoreFrame: WMRect; public let displayID: UInt32; public init(restoreFrame: WMRect, displayID: UInt32) { self.restoreFrame = restoreFrame; self.displayID = displayID } }
public enum FocusAction: Equatable, Sendable { case expand(FocusState), restore(FocusState) }
public enum FrameMutationOrder: Equatable, Sendable { case positionThenSize, sizeThenPosition }

public enum PlacementFramePolicy {
    /// Moving first makes an application adopt a destination display before it
    /// resizes. If the old size makes that intermediate position invalid, the
    /// reverse order can still succeed once the first attempt established the
    /// display. Only failure of both orders is a genuine reported constraint.
    /// Shrink before relocating so the old footprint cannot spill onto another
    /// display at the new origin. Defer all growth until after the move.
    public static func sizeBeforeMove(current: WMSize, desired: WMSize) -> WMSize {
        .init(width: min(current.width, desired.width), height: min(current.height, desired.height))
    }

    public static let mutationOrders: [FrameMutationOrder] = [.positionThenSize, .sizeThenPosition]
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
    private var focus: [WindowID: FocusState] = [:]
    public init() {}
    public mutating func clearFocus(for id: WindowID) { focus[id] = nil }

    public func preparedFocusAction(for id: WindowID, currentFrame: WMRect, displayID: UInt32) -> FocusAction {
        focus[id].map(FocusAction.restore) ?? .expand(.init(restoreFrame: currentFrame, displayID: displayID))
    }

    public mutating func commitFocusAction(_ action: FocusAction, for id: WindowID) {
        switch action {
        case .expand(let saved): focus[id] = saved
        case .restore: focus[id] = nil
        }
    }

    public func focusState(for id: WindowID) -> FocusState? { focus[id] }
    public mutating func remove(_ id: WindowID) { focus[id] = nil }
}

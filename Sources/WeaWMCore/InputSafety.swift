import Foundation

public enum InputDecision: Equatable, Sendable { case passThrough, consume, resetAndPassThrough }
public enum InputNotice: Equatable, Sendable { case accessibilityRequired, focusedWindowUnavailable, inputTapUnavailable, secureInputEnabled }
public enum InputSafetyEffect: Equatable, Sendable {
    case showOverlay(LayoutMode)
    case updateSelection(Set<Int>, SelectionStatus)
    case cancelOverlay
    case commit(LayoutMode, Set<LayoutOperation>)
    case dismissOverlay
    case releaseTarget
    case notice(InputNotice)
}
public struct InputResult: Equatable, Sendable {
    public var decision: InputDecision
    public var effects: [InputSafetyEffect]
    public init(_ decision: InputDecision = .passThrough, _ effects: [InputSafetyEffect] = []) { self.decision = decision; self.effects = effects }
}

public struct InputSafetyCoordinator: Sendable {
    public private(set) var machine: GestureMachine
    public private(set) var targetReady = false
    public private(set) var overlayVisible = false
    public private(set) var tapHealthy = true

    public init(machine: GestureMachine) { self.machine = machine }

    public mutating func handle(
        _ event: GestureEvent,
        authorized: Bool,
        tapIsHealthy: Bool,
        secureInputEnabled: Bool = false,
        captureTarget: (LayoutMode) -> Bool,
        targetIsValid: () -> Bool
    ) -> InputResult {
        guard tapHealthy, tapIsHealthy else { return reset(notice: .inputTapUnavailable, preserveTapHealth: true) }

        if machine.active == nil {
            let effects = machine.handle(event)
            guard effects.count <= 1 else { return reset() }
            guard case .requestActivation(let mode)? = effects.first else {
                return effects.isEmpty ? .init() : reset()
            }
            guard authorized else { return reset(notice: .accessibilityRequired) }
            guard !secureInputEnabled else { return secureInputBlocked() }
            guard captureTarget(mode) else { return reset(notice: .focusedWindowUnavailable) }
            guard machine.arm(mode) else { return reset() }
            targetReady = true; overlayVisible = true
            return .init(.passThrough, [.showOverlay(mode)])
        }

        guard authorized else { return reset(notice: .accessibilityRequired) }
        guard !secureInputEnabled else { return secureInputBlocked() }
        // The target was validated when the gesture armed. Do not make selection
        // swallowing depend on repeated AX queries: applications can transiently
        // reject those queries even though the captured window remains usable.
        // Revalidate immediately before commit, while cancellation remains an
        // unconditional escape hatch that deliberately returns input to macOS.
        guard targetReady else { return reset() }

        let gestureEffects = machine.handle(event)
        if gestureEffects.contains(where: { if case .commit = $0 { return true }; return false }),
           !targetIsValid() {
            return reset(notice: .focusedWindowUnavailable)
        }
        var result = InputResult()
        for effect in gestureEffects {
            switch effect {
            case .updateSelection(let cells, let status): result.effects.append(.updateSelection(cells, status))
            case .cancelOverlay: result.effects.append(.cancelOverlay)
            case .commit(let mode, let selected):
                guard targetReady else { return reset() }
                result.effects.append(.commit(mode, selected))
            case .dismissOverlay:
                overlayVisible = false; targetReady = false
                result.effects.append(contentsOf: [.dismissOverlay, .releaseTarget])
            case .swallow: result.decision = .consume
            case .noOp: break
            case .requestActivation: return reset()
            }
        }
        if case .flags = event { result.decision = .passThrough }
        if result.decision == .consume, machine.active == nil { return reset() }
        return result
    }

    /// Starting or recreating the native tap must update the coordinator as one
    /// operation; a successful native start alone leaves a revoked tap unhealthy.
    public mutating func startTap(using start: () -> Bool) -> InputResult {
        tapRecovery(succeeded: start())
    }

    public mutating func tapDisabled() -> InputResult { tapHealthy = false; return reset(preserveTapHealth: true) }
    public mutating func tapRecovery(succeeded: Bool) -> InputResult {
        tapHealthy = succeeded
        return succeeded ? .init() : reset(notice: .inputTapUnavailable, preserveTapHealth: true)
    }

    public mutating func shutdown() -> InputResult {
        tapHealthy = false
        return reset(preserveTapHealth: true)
    }

    public mutating func secureInputBlocked() -> InputResult { reset(notice: .secureInputEnabled) }

    public mutating func unexpectedInput() -> InputResult { reset() }

    private mutating func reset(notice: InputNotice? = nil, preserveTapHealth: Bool = false) -> InputResult {
        machine.reset(); targetReady = false; overlayVisible = false
        if !preserveTapHealth { tapHealthy = true }
        var effects: [InputSafetyEffect] = [.dismissOverlay, .releaseTarget]
        if let notice { effects.append(.notice(notice)) }
        return .init(.resetAndPassThrough, effects)
    }
}

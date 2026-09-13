import Foundation

public enum InputDecision: Equatable, Sendable { case passThrough, consume, resetAndPassThrough }
public enum InputNotice: Equatable, Sendable { case accessibilityRequired, focusedWindowUnavailable, inputTapUnavailable }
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
            guard captureTarget(mode) else { return reset(notice: .focusedWindowUnavailable) }
            guard machine.arm(mode) else { return reset() }
            targetReady = true; overlayVisible = true
            return .init(.passThrough, [.showOverlay(mode)])
        }

        guard authorized else { return reset(notice: .accessibilityRequired) }
        let cancellationEvent: Bool = {
            if case .keyDown(let key) = event { return key == machine.cancel }
            if case .flags(let modifiers) = event { return machine.cancel == .rightCommand && modifiers.contains(.rightCommand) }
            return false
        }()
        // Cancellation must remain available even if the captured window closed;
        // it is also the escape hatch that deliberately returns input to macOS.
        if !cancellationEvent {
            guard targetReady, targetIsValid() else { return reset(notice: .focusedWindowUnavailable) }
        }

        let gestureEffects = machine.handle(event)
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

    public mutating func tapDisabled() -> InputResult { tapHealthy = false; return reset(preserveTapHealth: true) }
    public mutating func tapRecovery(succeeded: Bool) -> InputResult {
        tapHealthy = succeeded
        return succeeded ? .init() : reset(notice: .inputTapUnavailable, preserveTapHealth: true)
    }

    public mutating func shutdown() -> InputResult {
        tapHealthy = false
        return reset(preserveTapHealth: true)
    }

    public mutating func unexpectedInput() -> InputResult { reset() }

    private mutating func reset(notice: InputNotice? = nil, preserveTapHealth: Bool = false) -> InputResult {
        machine.reset(); targetReady = false; overlayVisible = false
        if !preserveTapHealth { tapHealthy = true }
        var effects: [InputSafetyEffect] = [.dismissOverlay, .releaseTarget]
        if let notice { effects.append(.notice(notice)) }
        return .init(.resetAndPassThrough, effects)
    }
}

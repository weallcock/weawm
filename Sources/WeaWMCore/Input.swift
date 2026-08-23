import Foundation

public enum PhysicalModifier: String, CaseIterable, Codable, Sendable { case leftCommand, rightCommand, leftOption, rightOption, leftControl, rightControl, leftShift, rightShift, command, option, control, shift }
public enum PhysicalKey: String, CaseIterable, Codable, Sendable {
    case keypad0, keypad1, keypad2, keypad3, keypad4, keypad5, keypad6, keypad7, keypad8, keypad9, keypadEnter
    case digit0, digit1, digit2, digit3, digit4, digit5, digit6, digit7, digit8, digit9, `return`
    case rightCommand, escape
}
public enum InputProfile: String, Sendable { case keypad, compact }
public enum LayoutMode: String, Sendable { case half, thirds }
public enum LayoutOperation: Hashable, Sendable { case cell(Int), undo, focusSize }

public struct KeyMapping: Equatable, Sendable {
    public var cells: [Int: PhysicalKey]
    public var undo: PhysicalKey
    public var focusSize: PhysicalKey
    public init(cells: [Int: PhysicalKey], undo: PhysicalKey, focusSize: PhysicalKey) { self.cells = cells; self.undo = undo; self.focusSize = focusSize }
    public func operation(for key: PhysicalKey) -> LayoutOperation? {
        if key == undo { return .undo }; if key == focusSize { return .focusSize }
        return cells.first(where: { $0.value == key }).map { .cell($0.key) }
    }
}

public enum GestureEvent: Equatable, Sendable { case flags(Set<PhysicalModifier>), keyDown(PhysicalKey), keyUp(PhysicalKey) }
public enum GestureEffect: Equatable, Sendable {
    case captureWindow(LayoutMode), showOverlay(LayoutMode), updateSelection(Set<Int>, Bool), cancelOverlay
    case commit(LayoutMode, Set<LayoutOperation>), dismissOverlay, swallow, noOp
}

public struct GestureMachine: Sendable {
    public struct Active: Sendable { var mode: LayoutMode; var chord: Set<PhysicalModifier>; var selected: Set<LayoutOperation> = []; var canceled = false }
    public private(set) var held: Set<PhysicalModifier> = []
    public private(set) var active: Active?
    public var halfChord: Set<PhysicalModifier>; public var thirdsChord: Set<PhysicalModifier>; public var cancel: PhysicalKey
    public var keypad: KeyMapping; public var compact: KeyMapping
    public init(halfChord: Set<PhysicalModifier>, thirdsChord: Set<PhysicalModifier>, cancel: PhysicalKey, keypad: KeyMapping, compact: KeyMapping) {
        self.halfChord = halfChord; self.thirdsChord = thirdsChord; self.cancel = cancel; self.keypad = keypad; self.compact = compact
    }
    public mutating func abort() { active = nil }
    public mutating func handle(_ event: GestureEvent) -> [GestureEffect] {
        switch event {
        case .flags(let modifiers):
            held = modifiers
            if var current = active {
                if cancel == .rightCommand, held.contains(.rightCommand), !current.canceled {
                    current.canceled = true; active = current
                    return [.cancelOverlay]
                }
                if current.chord.isDisjoint(with: held) {
                    active = nil
                    return current.canceled || current.selected.isEmpty ? [.dismissOverlay] : [.commit(current.mode, current.selected), .dismissOverlay]
                }
                return []
            }
            let mode: LayoutMode? = halfChord.isSubset(of: held) ? .half : (thirdsChord.isSubset(of: held) ? .thirds : nil)
            if let mode { active = .init(mode: mode, chord: mode == .half ? halfChord : thirdsChord); return [.captureWindow(mode), .showOverlay(mode)] }
            return []
        case .keyDown(let key):
            guard var current = active else { return [] }
            if key == cancel { current.canceled = true; active = current; return [.cancelOverlay, .swallow] }
            guard !current.canceled else { return [.swallow] }
            let profile: KeyMapping = key.rawValue.hasPrefix("keypad") ? keypad : compact
            let op: LayoutOperation? = current.mode == .thirds ? profile.cells.first(where: { $0.value == key }).map { .cell($0.key) } : profile.operation(for: key)
            if let op {
                current.selected.insert(op); active = current
                let cells = Set(current.selected.compactMap { if case .cell(let n) = $0 { return n }; return nil })
                let valid = current.mode == .half ? current.selected.count <= 1 : GridGeometry.isFilledRectangle(Set(cells.compactMap(GridCell.keypad)), columns: 3, rows: 3)
                return [.updateSelection(cells, valid), .swallow]
            }
            return [.swallow]
        case .keyUp:
            return active == nil ? [] : [.swallow]
        }
    }
}

import Foundation

public enum PhysicalModifier: String, CaseIterable, Codable, Sendable { case leftCommand, rightCommand, leftOption, rightOption, leftControl, rightControl, leftShift, rightShift, command, option, control, shift }
public enum PhysicalKey: String, CaseIterable, Codable, Sendable {
    case keypad0, keypad1, keypad2, keypad3, keypad4, keypad5, keypad6, keypad7, keypad8, keypad9, keypadEnter
    case digit0, digit1, digit2, digit3, digit4, digit5, digit6, digit7, digit8, digit9, `return`
    case rightCommand, escape
}
public enum InputProfile: String, Sendable { case keypad, compact }
public enum LayoutMode: String, Sendable { case quarters, thirds }
public enum LayoutOperation: Hashable, Sendable { case cell(Int), focusSize }
public enum SelectionStatus: Equatable, Sendable { case valid, invalid, focusSize }

public enum QuartersSelection: Equatable, Sendable {
    case empty
    case placement(Set<GridCell>)
    case focusSize
    case invalid(String)
}

public enum QuartersMode {
    public static let corners: Set<Int> = [1, 3, 7, 9]
    public static func resolve(_ operations: Set<LayoutOperation>) -> QuartersSelection {
        if operations.isEmpty { return .empty }
        let digits = Set(operations.compactMap { if case .cell(let digit) = $0 { return digit }; return nil })
        if operations.contains(.focusSize) {
            return operations.count == 1 ? .focusSize : .invalid("Selection must form one valid rectangle in quarters mode.")
        }
        guard digits.isSubset(of: corners), digits.count == operations.count else {
            return .invalid("Selection must form one valid rectangle in quarters mode.")
        }
        let cells = Set(digits.compactMap(GridCell.quarters))
        return GridGeometry.isFilledRectangle(cells, columns: 2, rows: 2)
            ? .placement(cells)
            : .invalid("Selection must form one valid rectangle in quarters mode.")
    }
    public static func status(_ operations: Set<LayoutOperation>) -> SelectionStatus {
        switch resolve(operations) {
        case .focusSize: return .focusSize
        case .invalid: return .invalid
        default: return .valid
        }
    }
}

public struct OverlayLayout: Equatable, Sendable {
    public let columns: Int
    public let rows: Int
    public let digits: Set<Int>
    public let showsFocusLegend: Bool
    public static func forMode(_ mode: LayoutMode) -> Self {
        mode == .quarters
            ? .init(columns: 2, rows: 2, digits: QuartersMode.corners, showsFocusLegend: true)
            : .init(columns: 3, rows: 3, digits: Set(1...9), showsFocusLegend: true)
    }
}

public struct KeyMapping: Equatable, Sendable {
    public var cells: [Int: PhysicalKey]
    public var focusSize: PhysicalKey
    public init(cells: [Int: PhysicalKey], focusSize: PhysicalKey) { self.cells = cells; self.focusSize = focusSize }
}

public enum GestureEvent: Equatable, Sendable {
    case flags(Set<PhysicalModifier>)
    case keyDown(PhysicalKey), keyUp(PhysicalKey)
    case unmappedKeyDown(Int), unmappedKeyUp(Int)
}
public enum GestureEffect: Equatable, Sendable {
    case requestActivation(LayoutMode), updateSelection(Set<Int>, SelectionStatus), cancelOverlay
    case commit(LayoutMode, Set<LayoutOperation>), dismissOverlay, swallow, noOp
}

public struct GestureMachine: Sendable {
    public struct Active: Sendable { public var mode: LayoutMode; var chord: Set<PhysicalModifier>; public var selected: Set<LayoutOperation> = [] }
    public private(set) var held: Set<PhysicalModifier> = []
    public private(set) var bypassed = false
    public private(set) var active: Active?
    private var heldKeys: Set<PhysicalKey> = []
    private var heldUnmappedKeys: Set<Int> = []
    /// Count-only diagnostics: never exposes keys typed outside the harness.
    public var trackingSummary: String {
        "bypassed=\(bypassed) modifiers=\(held.count) mapped_keys=\(heldKeys.count) unmapped_keys=\(heldUnmappedKeys.count) active=\(active != nil) quarters_chord=\(quartersChord.isSubset(of: held)) thirds_chord=\(thirdsChord.isSubset(of: held))"
    }
    public var quartersChord: Set<PhysicalModifier>; public var thirdsChord: Set<PhysicalModifier>; public var cancel: PhysicalKey
    public var keypad: KeyMapping; public var compact: KeyMapping
    public init(quartersChord: Set<PhysicalModifier>, thirdsChord: Set<PhysicalModifier>, cancel: PhysicalKey, keypad: KeyMapping, compact: KeyMapping) {
        self.quartersChord = quartersChord; self.thirdsChord = thirdsChord; self.cancel = cancel; self.keypad = keypad; self.compact = compact
    }
    public mutating func arm(_ mode: LayoutMode) -> Bool {
        let chord = mode == .quarters ? quartersChord : thirdsChord
        guard active == nil, !bypassed, chord.isSubset(of: held) else { return false }
        active = .init(mode: mode, chord: chord); return true
    }
    public mutating func reset() { active = nil; bypassed = false; held = []; heldKeys = []; heldUnmappedKeys = [] }
    public mutating func abort() { reset() }
    public mutating func handle(_ event: GestureEvent) -> [GestureEffect] {
        track(event)
        if bypassed {
            if held.isEmpty, heldKeys.isEmpty, heldUnmappedKeys.isEmpty { bypassed = false }
            return []
        }
        switch event {
        case .flags:
            if let current = active {
                if cancel == .rightCommand, held.contains(.rightCommand) {
                    active = nil; bypassed = true
                    return [.cancelOverlay, .dismissOverlay]
                }
                if current.chord.isDisjoint(with: held) {
                    active = nil
                    return current.selected.isEmpty ? [.dismissOverlay] : [.commit(current.mode, current.selected), .dismissOverlay]
                }
                return []
            }
            let mode: LayoutMode? = quartersChord.isSubset(of: held) ? .quarters : (thirdsChord.isSubset(of: held) ? .thirds : nil)
            if let mode { return [.requestActivation(mode)] }
            return []
        case .keyDown(let key):
            guard var current = active else { return [] }
            if key == cancel { active = nil; bypassed = true; return [.cancelOverlay, .dismissOverlay] }
            let profile: KeyMapping = key.rawValue.hasPrefix("keypad") ? keypad : compact
            let mappedCell = profile.cells.first(where: { $0.value == key }).map { $0.key }
            let op: LayoutOperation? = key == profile.focusSize
                ? .focusSize
                : (current.mode == .thirds ? mappedCell.map(LayoutOperation.cell) : mappedCell.flatMap { QuartersMode.corners.contains($0) ? .cell($0) : nil })
            if let op {
                current.selected.insert(op); active = current
                let cells = Set(current.selected.compactMap { if case .cell(let n) = $0 { return n }; return nil })
                let status: SelectionStatus = current.selected.contains(.focusSize)
                    ? (current.selected.count == 1 ? .focusSize : .invalid)
                    : (current.mode == .quarters ? QuartersMode.status(current.selected) : (GridGeometry.isFilledRectangle(Set(cells.compactMap(GridCell.keypad)), columns: 3, rows: 3) ? .valid : .invalid))
                return [.updateSelection(cells, status), .swallow]
            }
            return [.swallow]
        case .keyUp:
            return active == nil ? [] : [.swallow]
        case .unmappedKeyDown:
            return active == nil ? [] : [.swallow]
        case .unmappedKeyUp:
            return active == nil ? [] : [.swallow]
        }
    }

    private mutating func track(_ event: GestureEvent) {
        switch event {
        case .flags(let modifiers): held = modifiers
        case .keyDown(let key): heldKeys.insert(key)
        case .keyUp(let key): heldKeys.remove(key)
        case .unmappedKeyDown(let code): heldUnmappedKeys.insert(code)
        case .unmappedKeyUp(let code): heldUnmappedKeys.remove(code)
        }
    }
}

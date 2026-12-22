import Foundation

public struct WMPoint: Equatable, Sendable { public var x, y: Double; public init(x: Double, y: Double) { self.x = x; self.y = y } }
public struct WMSize: Equatable, Sendable { public var width, height: Double; public init(width: Double, height: Double) { self.width = width; self.height = height } }
public struct WMRect: Equatable, Sendable {
    public var origin: WMPoint; public var size: WMSize
    public init(x: Double, y: Double, width: Double, height: Double) { origin = .init(x: x, y: y); size = .init(width: width, height: height) }
    public var minX: Double { origin.x }; public var minY: Double { origin.y }
    public var maxX: Double { origin.x + size.width }; public var maxY: Double { origin.y + size.height }
    // Allow even very large multi-display layouts while excluding extreme AX values.
    package var isValidAXFrame: Bool {
        size.width > 0 && size.height > 0 &&
            [minX, minY, size.width, size.height].allSatisfy { $0.isFinite && abs($0) <= 1_000_000 }
    }
    public func inset(_ amount: Double) throws -> WMRect {
        guard amount >= 0 else { throw GeometryError.negativePadding }
        let result = WMRect(x: minX + amount, y: minY + amount, width: size.width - 2 * amount, height: size.height - 2 * amount)
        guard result.size.width > 0, result.size.height > 0 else { throw GeometryError.paddingTooLarge }
        return result
    }
}

public enum GeometryError: Error, Equatable { case negativePadding, paddingTooLarge, invalidSelection }
public struct GridCell: Hashable, Sendable { public let column, row: Int; public init(column: Int, row: Int) { self.column = column; self.row = row } }

public enum GridGeometry {
    /// Converts bottom-origin conceptual grid rows to top-origin Accessibility rows.
    public static func flippedRows(_ cells: Set<GridCell>, rows: Int) -> Set<GridCell> {
        Set(cells.map { GridCell(column: $0.column, row: rows - 1 - $0.row) })
    }

    public static func boundaries(origin: Double, length: Double, divisions: Int) -> [Double] {
        precondition(divisions > 0)
        return (0...divisions).map { (origin + length * Double($0) / Double(divisions)).rounded() }
    }
    public static func isFilledRectangle(_ cells: Set<GridCell>, columns: Int, rows: Int) -> Bool {
        guard !cells.isEmpty, cells.allSatisfy({ (0..<columns).contains($0.column) && (0..<rows).contains($0.row) }) else { return false }
        let xs = cells.map(\.column), ys = cells.map(\.row)
        let minX = xs.min()!, maxX = xs.max()!, minY = ys.min()!, maxY = ys.max()!
        return cells.count == (maxX - minX + 1) * (maxY - minY + 1) &&
            (minY...maxY).allSatisfy { y in (minX...maxX).allSatisfy { cells.contains(.init(column: $0, row: y)) } }
    }
    public static func region(in usable: WMRect, columns: Int, rows: Int, cells: Set<GridCell>, padding: Double) throws -> WMRect {
        guard isFilledRectangle(cells, columns: columns, rows: rows) else { throw GeometryError.invalidSelection }
        let xb = boundaries(origin: usable.minX, length: usable.size.width, divisions: columns)
        let yb = boundaries(origin: usable.minY, length: usable.size.height, divisions: rows)
        let minC = cells.map(\.column).min()!, maxC = cells.map(\.column).max()!
        let minR = cells.map(\.row).min()!, maxR = cells.map(\.row).max()!
        return try WMRect(x: xb[minC], y: yb[minR], width: xb[maxC + 1] - xb[minC], height: yb[maxR + 1] - yb[minR]).inset(padding)
    }
    /// Converts an AppKit bottom-left rectangle to the Accessibility top-left global coordinate space.
    public static func appKitToAccessibility(_ rect: WMRect, primaryScreenTop: Double) -> WMRect {
        WMRect(x: rect.minX, y: primaryScreenTop - rect.maxY, width: rect.size.width, height: rect.size.height)
    }
    public static func accessibilityToAppKit(_ rect: WMRect, primaryScreenTop: Double) -> WMRect {
        WMRect(x: rect.minX, y: primaryScreenTop - rect.maxY, width: rect.size.width, height: rect.size.height)
    }
    public static func constrained(_ rect: WMRect, to frame: WMRect) -> WMRect {
        let width = min(rect.size.width, frame.size.width), height = min(rect.size.height, frame.size.height)
        return WMRect(x: min(max(rect.minX, frame.minX), frame.maxX - width), y: min(max(rect.minY, frame.minY), frame.maxY - height), width: width, height: height)
    }
}

public extension GridCell {
    /// Numeric keypad geography, with row zero at the bottom.
    static func keypad(_ digit: Int) -> GridCell? {
        guard (1...9).contains(digit) else { return nil }
        return .init(column: (digit - 1) % 3, row: (digit - 1) / 3)
    }
    /// Quarters mode corner geography, with row zero at the bottom.
    static func quarters(_ digit: Int) -> GridCell? {
        switch digit {
        case 1: return .init(column: 0, row: 0)
        case 3: return .init(column: 1, row: 0)
        case 7: return .init(column: 0, row: 1)
        case 9: return .init(column: 1, row: 1)
        default: return nil
        }
    }
}

public enum FrameFeedbackPolicy {
    /// Allow small app-imposed adjustments without treating placement as a
    /// visible failure. Placement retries retain their stricter accuracy check.
    public static func shouldWarn(desired: WMRect, actual: WMRect) -> Bool {
        abs(actual.minX - desired.minX) > 8
            || abs(actual.minY - desired.minY) > 8
            || abs(actual.size.width - desired.size.width) > 8
            || abs(actual.size.height - desired.size.height) > 8
    }
}

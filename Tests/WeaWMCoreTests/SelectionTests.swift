import XCTest
@testable import WeaWMCore

final class SelectionTests: XCTestCase {
    func testEveryFilledRectangleAndSingles() { for minX in 0..<3 { for maxX in minX..<3 { for minY in 0..<3 { for maxY in minY..<3 { let cells = Set((minY...maxY).flatMap { y in (minX...maxX).map { GridCell(column:$0,row:y) } }); XCTAssertTrue(GridGeometry.isFilledRectangle(cells,columns:3,rows:3)) } } } } }
    func testInvalidShapes() { let sets: [Set<GridCell>] = [[.init(column:0,row:0),.init(column:1,row:0),.init(column:0,row:1)], [.init(column:0,row:0),.init(column:2,row:0)], [.init(column:0,row:0),.init(column:2,row:0),.init(column:0,row:2),.init(column:2,row:2)]]; for cells in sets { XCTAssertFalse(GridGeometry.isFilledRectangle(cells,columns:3,rows:3)) } }
    func testSetIsIdempotentAndOrderIndependent() { let a = Set([GridCell.keypad(7)!, GridCell.keypad(8)!, GridCell.keypad(7)!]); let b = Set([GridCell.keypad(8)!, GridCell.keypad(7)!]); XCTAssertEqual(a,b); XCTAssertTrue(GridGeometry.isFilledRectangle(a,columns:3,rows:3)) }
    func testQuartersSinglesAndAdjacentPairsAreValid() {
        for digits in [Set([7]), [9], [1], [3], [7, 9], [1, 3], [7, 1], [9, 3], [1, 3, 7, 9]] {
            guard case .placement = QuartersMode.resolve(Set(digits.map(LayoutOperation.cell))) else { return XCTFail("Expected valid selection: \(digits)") }
        }
    }
    func testAllQuartersCornersCoverTheUsableAreaAsAnOrdinaryPlacement() throws {
        let selection = Set(QuartersMode.corners.map(LayoutOperation.cell))
        guard case .placement(let cells) = QuartersMode.resolve(selection) else { return XCTFail("Expected placement") }
        XCTAssertEqual(QuartersMode.status(selection), .valid)
        let usable = WMRect(x: -832, y: -2197, width: 2560, height: 1080)
        XCTAssertEqual(try GridGeometry.region(in: usable, columns: 2, rows: 2, cells: cells, padding: 2), try usable.inset(2))
    }
    func testQuartersInvalidSelectionsAndMessages() {
        for digits in [Set([7, 3]), [9, 1]] {
            XCTAssertEqual(QuartersMode.resolve(Set(digits.map(LayoutOperation.cell))), .invalid("Selection must form one valid rectangle in quarters mode."))
        }
        for omitted in QuartersMode.corners {
            let digits = QuartersMode.corners.subtracting([omitted])
            XCTAssertEqual(QuartersMode.resolve(Set(digits.map(LayoutOperation.cell))), .invalid("Selection must form one valid rectangle in quarters mode."))
        }
        for corner in QuartersMode.corners {
            XCTAssertEqual(QuartersMode.resolve([.focusSize, .cell(corner)]), .invalid("Selection must form one valid rectangle in quarters mode."))
        }
    }
    func testQuartersFocusAndEmptyDoNotResolveAsPlacements() {
        XCTAssertEqual(QuartersMode.resolve([.focusSize]), .focusSize)
        XCTAssertEqual(QuartersMode.resolve([]), .empty)
        let id = WindowID(pid: 1, token: 1), focus = WMRect(x: 5, y: 6, width: 7, height: 8)
        var state = WindowStateStore(); state.commitFocusAction(.expand(.init(restoreFrame: focus, displayID: 9)), for: id)
        for selection in [QuartersMode.resolve([]), QuartersMode.resolve([.cell(7), .cell(3)])] {
            if case .placement = selection { XCTFail("Invalid/empty selection must not place") }
            XCTAssertEqual(state.focusState(for: id)?.restoreFrame, focus)
        }
    }
    func testOverlayLayoutsKeepQuartersAndThirdsDistinct() {
        XCTAssertEqual(OverlayLayout.forMode(.quarters), .init(columns: 2, rows: 2, digits: [1, 3, 7, 9], showsFocusLegend: true))
        XCTAssertEqual(OverlayLayout.forMode(.thirds), .init(columns: 3, rows: 3, digits: Set(1...9), showsFocusLegend: true))
    }
}

import XCTest
@testable import WeaWMCore

final class SelectionTests: XCTestCase {
    func testEveryFilledRectangleAndSingles() { for minX in 0..<3 { for maxX in minX..<3 { for minY in 0..<3 { for maxY in minY..<3 { let cells = Set((minY...maxY).flatMap { y in (minX...maxX).map { GridCell(column:$0,row:y) } }); XCTAssertTrue(GridGeometry.isFilledRectangle(cells,columns:3,rows:3)) } } } } }
    func testInvalidShapes() { let sets: [Set<GridCell>] = [[.init(column:0,row:0),.init(column:1,row:0),.init(column:0,row:1)], [.init(column:0,row:0),.init(column:2,row:0)], [.init(column:0,row:0),.init(column:2,row:0),.init(column:0,row:2),.init(column:2,row:2)]]; for cells in sets { XCTAssertFalse(GridGeometry.isFilledRectangle(cells,columns:3,rows:3)) } }
    func testSetIsIdempotentAndOrderIndependent() { let a = Set([GridCell.keypad(7)!, GridCell.keypad(8)!, GridCell.keypad(7)!]); let b = Set([GridCell.keypad(8)!, GridCell.keypad(7)!]); XCTAssertEqual(a,b); XCTAssertTrue(GridGeometry.isFilledRectangle(a,columns:3,rows:3)) }
}

import XCTest
@testable import WeaWMCore

final class GeometryTests: XCTestCase {
    let frame = WMRect(x: 0, y: 0, width: 1000, height: 900)
    func testSharedUnevenBoundaries() { XCTAssertEqual(GridGeometry.boundaries(origin: 0, length: 1000, divisions: 3), [0,333,667,1000]); XCTAssertEqual(GridGeometry.boundaries(origin: -1919, length: 1919, divisions: 3), [-1919,-1279,-640,0]) }
    func testAllThirdCells() throws {
        for digit in 1...9 { let c = GridCell.keypad(digit)!; let r = try GridGeometry.region(in: frame, columns: 3, rows: 3, cells: [c], padding: 0); XCTAssertEqual(r.size.height, 300); XCTAssertGreaterThan(r.size.width, 332) }
    }
    func testEveryHalfDirection() throws {
        for digit in 1...9 {
            let c = GridCell.keypad(digit)!; let xs = c.column == 1 ? 0...1 : (c.column == 0 ? 0...0 : 1...1), ys = c.row == 1 ? 0...1 : (c.row == 0 ? 0...0 : 1...1)
            let cells = Set(ys.flatMap { y in xs.map { GridCell(column: $0, row: y) } }); let r = try GridGeometry.region(in: frame, columns: 2, rows: 2, cells: cells, padding: 0)
            XCTAssertEqual(r.size.width, digit % 3 == 2 ? 1000 : 500); XCTAssertEqual(r.size.height, (4...6).contains(digit) ? 900 : 450)
        }
    }
    func testMultiCellAndOrigins() throws { let r = try GridGeometry.region(in: WMRect(x: -1200, y: 900, width: 1000, height: 901), columns: 3, rows: 3, cells: [.init(column:0,row:0),.init(column:1,row:0),.init(column:0,row:1),.init(column:1,row:1)], padding: 0); XCTAssertEqual(r, WMRect(x:-1200,y:900,width:667,height:601)) }
    func testCoordinateConversionRoundTripForDisplaysAroundPrimary() { for rect in [WMRect(x:0,y:0,width:1000,height:800), WMRect(x:-900,y:0,width:900,height:700), WMRect(x:0,y:800,width:900,height:600), WMRect(x:0,y:-700,width:900,height:700)] { XCTAssertEqual(GridGeometry.accessibilityToAppKit(GridGeometry.appKitToAccessibility(rect, primaryScreenTop: 800), primaryScreenTop: 800), rect) } }
    func testKeypadRowsFlipForAccessibilityCoordinates() { XCTAssertEqual(GridGeometry.flippedRows([GridCell.keypad(1)!], rows: 3), [.init(column: 0, row: 2)]); XCTAssertEqual(GridGeometry.flippedRows([GridCell.keypad(7)!], rows: 3), [.init(column: 0, row: 0)]) }
    func testPaddingAndAdjacentGap() throws { for p in [0.0,1,2] { let l = try GridGeometry.region(in: frame, columns: 2, rows: 2, cells: [.init(column:0,row:0)], padding:p), r = try GridGeometry.region(in: frame, columns:2,rows:2,cells:[.init(column:1,row:0)],padding:p); XCTAssertEqual(r.minX-l.maxX, 2*p) } }
    func testPaddingFailures() { XCTAssertThrowsError(try frame.inset(-1)); XCTAssertThrowsError(try GridGeometry.region(in: WMRect(x:0,y:0,width:4,height:4), columns:2,rows:2,cells:[.init(column:0,row:0)],padding:1)) }
    func testVisibleFrameIsUsedAsSupplied() throws { let visible = WMRect(x:0,y:25,width:1000,height:735); let r = try GridGeometry.region(in:visible,columns:2,rows:2,cells:[.init(column:0,row:0)],padding:0); XCTAssertEqual(r.minY,25); XCTAssertEqual(r.size.height,368) }
}

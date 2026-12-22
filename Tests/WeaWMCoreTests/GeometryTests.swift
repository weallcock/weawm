import XCTest
@testable import WeaWMCore

final class GeometryTests: XCTestCase {
    func testAXFrameBounds() {
        XCTAssertTrue(WMRect(x: -1_000_000, y: 1_000_000, width: 1_000_000, height: 1).isValidAXFrame)
        for bad in [Double.nan, .infinity, -.infinity, -1_000_001, 1_000_001] {
            XCTAssertFalse(WMRect(x: bad, y: 0, width: 1, height: 1).isValidAXFrame)
            XCTAssertFalse(WMRect(x: 0, y: bad, width: 1, height: 1).isValidAXFrame)
        }
        for bad in [Double.nan, .infinity, -1, 0, 1_000_001] {
            XCTAssertFalse(WMRect(x: 0, y: 0, width: bad, height: 1).isValidAXFrame)
            XCTAssertFalse(WMRect(x: 0, y: 0, width: 1, height: bad).isValidAXFrame)
        }
    }

    func testSmallTerminalAdjustmentDoesNotWarnButOutlookMinimumWidthDoes() {
        XCTAssertFalse(FrameFeedbackPolicy.shouldWarn(
            desired: .init(x: -830, y: -1048, width: 1276, height: 1046),
            actual: .init(x: -830, y: -1046, width: 1276, height: 1043)))
        XCTAssertTrue(FrameFeedbackPolicy.shouldWarn(
            desired: .init(x: 2, y: 35, width: 860, height: 1080),
            actual: .init(x: 2, y: 35, width: 1148, height: 1080)))
        XCTAssertTrue(FrameFeedbackPolicy.shouldWarn(
            desired: .init(x: 0, y: 0, width: 860, height: 1080),
            actual: .init(x: 50, y: 0, width: 860, height: 1080)))
    }

    let frame = WMRect(x: 0, y: 0, width: 1000, height: 900)
    func testSharedUnevenBoundaries() { XCTAssertEqual(GridGeometry.boundaries(origin: 0, length: 1000, divisions: 3), [0,333,667,1000]); XCTAssertEqual(GridGeometry.boundaries(origin: -1919, length: 1919, divisions: 3), [-1919,-1279,-640,0]) }
    func testAllThirdCells() throws {
        for digit in 1...9 { let c = GridCell.keypad(digit)!; let r = try GridGeometry.region(in: frame, columns: 3, rows: 3, cells: [c], padding: 0); XCTAssertEqual(r.size.height, 300); XCTAssertGreaterThan(r.size.width, 332) }
    }
    func testStickyQuartersRegionsAndVerticalOrientation() throws {
        let expected: [Set<Int>: WMRect] = [
            [7]: .init(x: 0, y: 0, width: 500, height: 450), [9]: .init(x: 500, y: 0, width: 500, height: 450),
            [1]: .init(x: 0, y: 450, width: 500, height: 450), [3]: .init(x: 500, y: 450, width: 500, height: 450),
            [7, 9]: .init(x: 0, y: 0, width: 1000, height: 450), [1, 3]: .init(x: 0, y: 450, width: 1000, height: 450),
            [7, 1]: .init(x: 0, y: 0, width: 500, height: 900), [9, 3]: .init(x: 500, y: 0, width: 500, height: 900)
        ]
        for (digits, region) in expected {
            guard case .placement(let cells) = QuartersMode.resolve(Set(digits.map(LayoutOperation.cell))) else { return XCTFail("Expected valid quarters selection") }
            let axCells = GridGeometry.flippedRows(cells, rows: 2)
            XCTAssertEqual(try GridGeometry.region(in: frame, columns: 2, rows: 2, cells: axCells, padding: 0), region)
        }
    }
    func testMultiCellAndOrigins() throws { let r = try GridGeometry.region(in: WMRect(x: -1200, y: 900, width: 1000, height: 901), columns: 3, rows: 3, cells: [.init(column:0,row:0),.init(column:1,row:0),.init(column:0,row:1),.init(column:1,row:1)], padding: 0); XCTAssertEqual(r, WMRect(x:-1200,y:900,width:667,height:601)) }
    func testCoordinateConversionRoundTripForDisplaysAroundPrimary() { for rect in [WMRect(x:0,y:0,width:1000,height:800), WMRect(x:-900,y:0,width:900,height:700), WMRect(x:0,y:800,width:900,height:600), WMRect(x:0,y:-700,width:900,height:700)] { XCTAssertEqual(GridGeometry.accessibilityToAppKit(GridGeometry.appKitToAccessibility(rect, primaryScreenTop: 800), primaryScreenTop: 800), rect) } }
    func testKeypadRowsFlipForAccessibilityCoordinates() { XCTAssertEqual(GridGeometry.flippedRows([GridCell.keypad(1)!], rows: 3), [.init(column: 0, row: 2)]); XCTAssertEqual(GridGeometry.flippedRows([GridCell.keypad(7)!], rows: 3), [.init(column: 0, row: 0)]); XCTAssertEqual(GridGeometry.flippedRows([GridCell.quarters(1)!], rows: 2), [.init(column: 0, row: 1)]); XCTAssertEqual(GridGeometry.flippedRows([GridCell.quarters(7)!], rows: 2), [.init(column: 0, row: 0)]) }
    func testPaddingAndAdjacentGap() throws { for p in [0.0,1,2] { let l = try GridGeometry.region(in: frame, columns: 2, rows: 2, cells: [.init(column:0,row:0)], padding:p), r = try GridGeometry.region(in: frame, columns:2,rows:2,cells:[.init(column:1,row:0)],padding:p); XCTAssertEqual(r.minX-l.maxX, 2*p) } }
    func testPaddingFailures() { XCTAssertThrowsError(try frame.inset(-1)); XCTAssertThrowsError(try GridGeometry.region(in: WMRect(x:0,y:0,width:4,height:4), columns:2,rows:2,cells:[.init(column:0,row:0)],padding:1)) }
    func testVisibleFrameIsUsedAsSupplied() throws { let visible = WMRect(x:0,y:25,width:1000,height:735); let r = try GridGeometry.region(in:visible,columns:2,rows:2,cells:[.init(column:0,row:0)],padding:0); XCTAssertEqual(r.minY,25); XCTAssertEqual(r.size.height,368) }
}

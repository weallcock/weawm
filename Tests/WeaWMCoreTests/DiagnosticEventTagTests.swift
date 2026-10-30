import XCTest
@testable import WeaWMCore

final class DiagnosticEventTagTests: XCTestCase {
    func testGestureCorrelationAndForeignInputRejection() {
        for sequence: UInt32 in [0, 1, 7830, .max] {
            XCTAssertEqual(DiagnosticEventTag.decode(DiagnosticEventTag.encode(sequence)), sequence)
        }
        for foreign: Int64 in [0, 1, -1, 0x5745000000000000] {
            XCTAssertNil(DiagnosticEventTag.decode(foreign))
        }
    }
}

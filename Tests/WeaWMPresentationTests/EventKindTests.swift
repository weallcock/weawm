import XCTest
import WeaWMCore
@testable import WeaWM

final class EventKindTests: XCTestCase {
    func testLogKindsExcludePhysicalKeysAndCodes() {
        XCTAssertEqual(AppController.eventKind(.flags([.leftShift])), "modifiers")
        XCTAssertEqual(AppController.eventKind(.keyDown(.digit1)), "key-down")
        XCTAssertEqual(AppController.eventKind(.unmappedKeyDown(48)), "key-down")
        XCTAssertEqual(AppController.eventKind(.keyUp(.escape)), "key-up")
        XCTAssertEqual(AppController.eventKind(.unmappedKeyUp(48)), "key-up")
    }
}

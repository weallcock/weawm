import XCTest
@testable import WeaWMCore

final class GestureTests: XCTestCase {
    func machine() -> GestureMachine { .init(halfChord:[.leftCommand,.leftOption],thirdsChord:[.leftCommand,.leftControl],cancel:.rightCommand,keypad:.init(cells:AppConfiguration.defaultCellsKeypad,undo:.keypad0,focusSize:.keypad5),compact:.init(cells:AppConfiguration.defaultCellsCompact,undo:.digit0,focusSize:.digit5)) }
    func testPhysicalActivationAndOverlay() { var m=machine(); XCTAssertTrue(m.handle(.flags([.rightCommand,.leftOption])).isEmpty); XCTAssertEqual(m.handle(.flags([.leftCommand,.leftOption])),[.captureWindow(.half),.showOverlay(.half)]) }
    func testCommitOnlyAfterEveryChordModifierReleased() { var m=machine(); _=m.handle(.flags([.leftCommand,.leftControl])); _=m.handle(.keyDown(.keypad7)); XCTAssertTrue(m.handle(.flags([.leftCommand])).isEmpty); XCTAssertTrue(m.handle(.flags([.leftCommand,.leftControl])).isEmpty); XCTAssertEqual(m.handle(.flags([])),[.commit(.thirds,[.cell(7)]),.dismissOverlay]) }
    func testEmptySilentAndCancel() { var m=machine(); _=m.handle(.flags([.leftCommand,.leftOption])); XCTAssertEqual(m.handle(.flags([])),[.dismissOverlay]); _=m.handle(.flags([.leftCommand,.leftOption])); XCTAssertEqual(m.handle(.flags([.leftCommand,.leftOption,.rightCommand])),[.cancelOverlay]); XCTAssertEqual(m.handle(.keyDown(.digit2)),[.swallow]); XCTAssertEqual(m.handle(.flags([])),[.dismissOverlay]) }
    func testKeysSwallowedAndSetsIdempotent() { var m=machine(); _=m.handle(.flags([.leftCommand,.leftControl])); XCTAssertEqual(m.handle(.keyDown(.escape)),[.swallow]); _=m.handle(.keyDown(.keypad7)); _=m.handle(.keyDown(.keypad7)); XCTAssertEqual(m.active?.selected,[.cell(7)]) }
}

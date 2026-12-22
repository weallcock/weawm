import XCTest
@testable import WeaWMCore

final class GestureTests: XCTestCase {
    func machine() -> GestureMachine { .init(quartersChord:[.leftCommand,.leftOption],thirdsChord:[.leftCommand,.leftControl],cancel:.rightCommand,keypad:.init(cells:AppConfiguration.defaultCellsKeypad,focusSize:.keypad0),compact:.init(cells:AppConfiguration.defaultCellsCompact,focusSize:.digit0)) }
    func quartersGesture(_ keys: [PhysicalKey]) -> [GestureEffect] {
        var machine = machine(); _ = machine.handle(.flags([.leftCommand, .leftOption])); XCTAssertTrue(machine.arm(.quarters))
        for key in keys { _ = machine.handle(.keyDown(key)) }
        return machine.handle(.flags([]))
    }
    func testPhysicalActivationRequestsButDoesNotArm() { var m=machine(); XCTAssertTrue(m.handle(.flags([.rightCommand,.leftOption])).isEmpty); XCTAssertEqual(m.handle(.flags([.leftCommand,.leftOption])),[.requestActivation(.quarters)]); XCTAssertNil(m.active); XCTAssertTrue(m.arm(.quarters)) }
    func testCommitOnlyAfterEveryChordModifierReleased() { var m=machine(); _=m.handle(.flags([.leftCommand,.leftControl])); XCTAssertTrue(m.arm(.thirds)); _=m.handle(.keyDown(.keypad7)); XCTAssertTrue(m.handle(.flags([.leftCommand])).isEmpty); XCTAssertTrue(m.handle(.flags([.leftCommand,.leftControl])).isEmpty); XCTAssertEqual(m.handle(.flags([])),[.commit(.thirds,[.cell(7)]),.dismissOverlay]) }
    func testEmptyGestureIsSilent() { var m=machine(); _=m.handle(.flags([.leftCommand,.leftOption])); XCTAssertTrue(m.arm(.quarters)); XCTAssertEqual(m.handle(.flags([])),[.dismissOverlay]) }
    func testCancelImmediatelyBypassesUntilEveryKeyIsReleased() {
        var m = machine(); _ = m.handle(.flags([.leftCommand, .leftControl])); XCTAssertTrue(m.arm(.thirds))
        XCTAssertEqual(m.handle(.flags([.leftCommand, .leftControl, .rightCommand])), [.cancelOverlay, .dismissOverlay])
        XCTAssertNil(m.active); XCTAssertTrue(m.bypassed)
        XCTAssertTrue(m.handle(.flags([.leftCommand, .leftControl])).isEmpty); XCTAssertTrue(m.bypassed)
        XCTAssertTrue(m.handle(.keyDown(.digit4)).isEmpty)
        XCTAssertTrue(m.handle(.unmappedKeyDown(49)).isEmpty)
        XCTAssertTrue(m.handle(.flags([])).isEmpty); XCTAssertTrue(m.bypassed)
        XCTAssertTrue(m.handle(.keyUp(.digit4)).isEmpty); XCTAssertTrue(m.bypassed)
        XCTAssertTrue(m.handle(.unmappedKeyUp(49)).isEmpty); XCTAssertFalse(m.bypassed)
        XCTAssertTrue(m.handle(.flags([.leftCommand, .leftControl])).contains(.requestActivation(.thirds)))
    }
    func testRightCommandDiscardsSelectedPlacementAndFocusThenAllowsFreshGesture() {
        for mode in [LayoutMode.quarters, .thirds] {
            let chord: Set<PhysicalModifier> = mode == .quarters ? [.leftCommand, .leftOption] : [.leftCommand, .leftControl]
            for key in [PhysicalKey.digit1, .keypad1, .digit0, .keypad0] {
                var m = machine()
                XCTAssertEqual(m.handle(.flags(chord)), [.requestActivation(mode)])
                XCTAssertTrue(m.arm(mode))
                _ = m.handle(.keyDown(key))
                XCTAssertFalse(m.active!.selected.isEmpty)
                _ = m.handle(.keyUp(key))
                XCTAssertEqual(m.handle(.flags(chord.union([.rightCommand]))), [.cancelOverlay, .dismissOverlay])
                XCTAssertNil(m.active)
                XCTAssertTrue(m.bypassed)
                // Releasing just right Command must not rearm the held chord.
                XCTAssertTrue(m.handle(.flags(chord)).isEmpty)
                XCTAssertTrue(m.bypassed)
                XCTAssertTrue(m.handle(.flags([])).isEmpty)
                XCTAssertFalse(m.bypassed)
                XCTAssertEqual(m.handle(.flags(chord)), [.requestActivation(mode)])
                XCTAssertTrue(m.arm(mode))
                _ = m.handle(.keyDown(.digit9))
                _ = m.handle(.keyUp(.digit9))
                XCTAssertEqual(m.handle(.flags([])), [.commit(mode, [.cell(9)]), .dismissOverlay])
            }
        }
    }

    func testKeysSwallowedAndSetsIdempotent() { var m=machine(); _=m.handle(.flags([.leftCommand,.leftControl])); XCTAssertTrue(m.arm(.thirds)); XCTAssertEqual(m.handle(.keyDown(.escape)),[.swallow]); _=m.handle(.keyDown(.keypad7)); _=m.handle(.keyDown(.keypad7)); XCTAssertEqual(m.active?.selected,[.cell(7)]) }
    func testQuartersPairsAreStickyOrderIndependentSets() {
        let pairs: [(PhysicalKey, PhysicalKey, Set<LayoutOperation>)] = [
            (.keypad7, .keypad9, [.cell(7), .cell(9)]), (.keypad1, .keypad3, [.cell(1), .cell(3)]),
            (.keypad7, .keypad1, [.cell(7), .cell(1)]), (.keypad9, .keypad3, [.cell(9), .cell(3)])
        ]
        for (first, second, expected) in pairs {
            XCTAssertEqual(quartersGesture([first, second]), [.commit(.quarters, expected), .dismissOverlay])
            XCTAssertEqual(quartersGesture([second, first]), [.commit(.quarters, expected), .dismissOverlay])
        }
        XCTAssertEqual(quartersGesture([.keypad7, .keypad7]), [.commit(.quarters, [.cell(7)]), .dismissOverlay])
    }
    func testAllQuartersCornersCommitCellsWithoutTogglingFocus() {
        for keys: [PhysicalKey] in [[.digit1, .digit7, .digit9, .digit3],
                                    [.keypad3, .keypad9, .keypad7, .keypad1, .keypad1]] {
            XCTAssertEqual(quartersGesture(keys), [.commit(.quarters, Set(QuartersMode.corners.map(LayoutOperation.cell))), .dismissOverlay])
        }
    }
    func testQuartersRecognizesOnlyCornersAndFocusSize() {
        for key in [PhysicalKey.keypad2, .keypad4, .keypad6, .keypad8] {
            var machine = machine(); _ = machine.handle(.flags([.leftCommand, .leftOption])); XCTAssertTrue(machine.arm(.quarters))
            XCTAssertEqual(machine.handle(.keyDown(key)), [.swallow])
            XCTAssertTrue(machine.active?.selected.isEmpty == true)
            XCTAssertEqual(machine.handle(.flags([])), [.dismissOverlay])
        }
        XCTAssertEqual(quartersGesture([.keypad0]), [.commit(.quarters, [.focusSize]), .dismissOverlay])
    }
    func testFocusWorksInThirdsModeAndCannotCombineWithCells() {
        var m = machine(); _ = m.handle(.flags([.leftCommand, .leftControl])); XCTAssertTrue(m.arm(.thirds))
        XCTAssertEqual(m.handle(.keyDown(.keypad0)), [.updateSelection([], .focusSize), .swallow])
        XCTAssertEqual(m.handle(.flags([])), [.commit(.thirds, [.focusSize]), .dismissOverlay])
        _ = m.handle(.keyUp(.keypad0)); _ = m.handle(.flags([.leftCommand, .leftControl])); XCTAssertTrue(m.arm(.thirds))
        _ = m.handle(.keyDown(.digit0))
        XCTAssertEqual(m.handle(.keyDown(.digit5)), [.updateSelection([5], .invalid), .swallow])
    }
    func testThirdsStickyBehaviorIsUnchanged() {
        var machine = machine(); _ = machine.handle(.flags([.leftCommand, .leftControl])); XCTAssertTrue(machine.arm(.thirds))
        XCTAssertEqual(machine.handle(.keyDown(.keypad7)), [.updateSelection([7], .valid), .swallow])
        XCTAssertEqual(machine.handle(.keyDown(.keypad8)), [.updateSelection([7, 8], .valid), .swallow])
        XCTAssertEqual(machine.handle(.flags([])), [.commit(.thirds, [.cell(7), .cell(8)]), .dismissOverlay])
    }
}

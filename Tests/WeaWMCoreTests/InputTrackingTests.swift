import XCTest
@testable import WeaWMCore

final class InputTrackingTests: XCTestCase {
    func testCancellationDoesNotRearmUntilAllUnmappedInputIsReleased() {
        let chord: Set<PhysicalModifier> = [.leftCommand, .leftOption]
        var machine = GestureMachine(quartersChord: chord, thirdsChord: [.leftCommand, .leftControl],
            cancel: .rightCommand,
            keypad: .init(cells: AppConfiguration.defaultCellsKeypad, focusSize: .keypad0),
            compact: .init(cells: AppConfiguration.defaultCellsCompact, focusSize: .digit0))
        _ = machine.handle(.unmappedKeyDown(48)) // A previously held Tab.
        _ = machine.handle(.flags(chord))
        XCTAssertTrue(machine.arm(.quarters))
        _ = machine.handle(.keyDown(.keypad0))
        _ = machine.handle(.keyUp(.keypad0))
        _ = machine.handle(.flags(chord.union([.rightCommand])))
        _ = machine.handle(.flags([]))
        XCTAssertTrue(machine.bypassed)
        XCTAssertTrue(machine.trackingSummary.contains("mapped_keys=0 unmapped_keys=1"))
        XCTAssertFalse(machine.trackingSummary.contains("48"), "Diagnostics must not expose key identities")
        XCTAssertEqual(machine.handle(.flags(chord)), [])
        XCTAssertFalse(machine.arm(.quarters))
        _ = machine.handle(.flags([]))
        _ = machine.handle(.unmappedKeyUp(48))
        XCTAssertFalse(machine.bypassed)
        XCTAssertEqual(machine.handle(.flags(chord)), [.requestActivation(.quarters)])
        XCTAssertTrue(machine.arm(.quarters))
    }
}

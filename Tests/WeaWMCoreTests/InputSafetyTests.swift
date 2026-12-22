import XCTest
@testable import WeaWMCore

final class InputSafetyTests: XCTestCase {
    let chord: Set<PhysicalModifier> = [.leftCommand, .leftOption]
    func coordinator() -> InputSafetyCoordinator {
        .init(machine: .init(quartersChord: chord, thirdsChord: [.leftCommand, .leftControl], cancel: .rightCommand,
            keypad: .init(cells: AppConfiguration.defaultCellsKeypad, focusSize: .keypad0),
            compact: .init(cells: AppConfiguration.defaultCellsCompact, focusSize: .digit0)))
    }
    func activate(_ input: inout InputSafetyCoordinator, authorized: Bool = true, capture: Bool = true) -> InputResult {
        input.handle(.flags(chord), authorized: authorized, tapIsHealthy: true, captureTarget: { _ in capture }, targetIsValid: { true })
    }

    func testPermissionRegrantSynchronizesNativeTapStartAndFreshGesture() {
        var input = coordinator()
        _ = activate(&input)
        _ = input.handle(.keyDown(.digit1), authorized: true, tapIsHealthy: true,
                         captureTarget: { _ in true }, targetIsValid: { true })
        _ = input.tapDisabled() // Permission polling stops the native tap.
        XCTAssertFalse(input.tapHealthy)
        var attempts = 0
        let failed = input.startTap { attempts += 1; return false }
        XCTAssertTrue(failed.effects.contains(.notice(.inputTapUnavailable)))
        XCTAssertFalse(input.tapHealthy)
        XCTAssertEqual(activate(&input).decision, .resetAndPassThrough)
        let recovered = input.startTap { attempts += 1; return true }
        XCTAssertEqual(attempts, 2)
        XCTAssertEqual(recovered, .init())
        XCTAssertTrue(input.tapHealthy)
        XCTAssertNil(input.machine.active)
        XCTAssertFalse(input.targetReady)
        XCTAssertEqual(activate(&input).effects, [.showOverlay(.quarters)])
        _ = input.handle(.keyDown(.digit9), authorized: true, tapIsHealthy: true,
                         captureTarget: { _ in true }, targetIsValid: { true })
        let committed = input.handle(.flags([]), authorized: true, tapIsHealthy: true,
                                     captureTarget: { _ in true }, targetIsValid: { true })
        XCTAssertTrue(committed.effects.contains(.commit(.quarters, [.cell(9)])))
        XCTAssertFalse(committed.effects.contains(.commit(.quarters, [.cell(1)])))
    }

    func testSecureInputBlocksActivationWithoutCapturingTarget() {
        var input = coordinator()
        let result = input.handle(.flags(chord), authorized: true, tapIsHealthy: true, secureInputEnabled: true,
            captureTarget: { _ in XCTFail("Blocked activation must not capture a window"); return true }, targetIsValid: { true })
        XCTAssertEqual(result.decision, .resetAndPassThrough)
        XCTAssertTrue(result.effects.contains(.notice(.secureInputEnabled)))
        XCTAssertNil(input.machine.active)
        XCTAssertFalse(input.targetReady)
        XCTAssertEqual(activate(&input).effects, [.showOverlay(.quarters)])
    }

    func testSecureInputDuringSelectionDiscardsPendingCommit() {
        var input = coordinator(); _ = activate(&input)
        _ = input.handle(.keyDown(.keypad7), authorized: true, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { true })
        let result = input.handle(.flags([]), authorized: true, tapIsHealthy: true, secureInputEnabled: true,
            captureTarget: { _ in XCTFail(); return true }, targetIsValid: { XCTFail(); return true })
        XCTAssertEqual(result.decision, .resetAndPassThrough)
        XCTAssertEqual(result.effects, [.dismissOverlay, .releaseTarget, .notice(.secureInputEnabled)])
        XCTAssertNil(input.machine.active)
        XCTAssertFalse(input.targetReady)
    }

    func testSecureInputPollingCancelsWithoutAnIncomingKey() {
        var input = coordinator(); _ = activate(&input)
        let result = input.secureInputBlocked()
        XCTAssertEqual(result.effects, [.dismissOverlay, .releaseTarget, .notice(.secureInputEnabled)])
        XCTAssertNil(input.machine.active)
        XCTAssertFalse(input.overlayVisible)
    }

    func testMissingOrRevokedPermissionBeforeActivationAlwaysPassesThrough() {
        var input = coordinator(); let activation = activate(&input, authorized: false)
        XCTAssertEqual(activation.decision, .resetAndPassThrough); XCTAssertNil(input.machine.active); XCTAssertFalse(input.overlayVisible)
        XCTAssertTrue(activation.effects.contains(.notice(.accessibilityRequired)))
        let subsequent = input.handle(.keyDown(.keypad7), authorized: false, tapIsHealthy: true, captureTarget: { _ in XCTFail(); return false }, targetIsValid: { XCTFail(); return false })
        XCTAssertEqual(subsequent, .init(.passThrough)); XCTAssertNil(input.machine.active)
    }

    func testPermissionRevokedImmediatelyBeforeActivationFailsOpen() {
        var input = coordinator(), captureCalls = 0
        let result = input.handle(.flags(chord), authorized: false, tapIsHealthy: true, captureTarget: { _ in captureCalls += 1; return true }, targetIsValid: { true })
        XCTAssertEqual(result.decision, .resetAndPassThrough); XCTAssertEqual(captureCalls, 0); XCTAssertNil(input.machine.active)
    }

    func testCaptureFailureAndNoFocusedWindowFailOpen() {
        var input = coordinator(), captureCalls = 0
        let result = input.handle(.flags(chord), authorized: true, tapIsHealthy: true, captureTarget: { _ in captureCalls += 1; return false }, targetIsValid: { true })
        XCTAssertEqual(captureCalls, 1); XCTAssertEqual(result.decision, .resetAndPassThrough); XCTAssertNil(input.machine.active); XCTAssertFalse(input.targetReady); XCTAssertFalse(input.overlayVisible)
        XCTAssertTrue(result.effects.contains(.notice(.focusedWindowUnavailable)))
        XCTAssertEqual(input.handle(.keyDown(.keypad7), authorized: true, tapIsHealthy: true, captureTarget: { _ in XCTFail(); return false }, targetIsValid: { XCTFail(); return false }).decision, .passThrough)
    }

    func testPermissionRevocationDuringGestureResetsWithoutCommit() {
        var input = coordinator(); XCTAssertEqual(activate(&input).decision, .passThrough)
        let result = input.handle(.keyDown(.keypad7), authorized: false, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { true })
        XCTAssertEqual(result.decision, .resetAndPassThrough); XCTAssertNil(input.machine.active); XCTAssertFalse(result.effects.contains { if case .commit = $0 { return true }; return false })
        XCTAssertTrue(result.effects.contains(.dismissOverlay)); XCTAssertTrue(result.effects.contains(.releaseTarget))
    }

    func testTransientTargetValidationFailureDoesNotPassSelectionThrough() {
        var input = coordinator(); _ = activate(&input)
        let result = input.handle(.keyDown(.keypad7), authorized: true, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { false })
        XCTAssertEqual(result.decision, .consume); XCTAssertNotNil(input.machine.active); XCTAssertTrue(input.overlayVisible); XCTAssertTrue(input.targetReady)
    }

    func testStaleTargetAtCommitResetsWithoutWindowOperation() {
        var input = coordinator(); _ = activate(&input)
        _ = input.handle(.keyDown(.keypad7), authorized: true, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { XCTFail(); return false })
        let result = input.handle(.flags([]), authorized: true, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { false })
        XCTAssertEqual(result.decision, .resetAndPassThrough); XCTAssertNil(input.machine.active); XCTAssertFalse(input.overlayVisible); XCTAssertFalse(input.targetReady)
        XCTAssertFalse(result.effects.contains { if case .commit = $0 { return true }; return false })
    }

    func testUnexpectedInputDefaultsToResetAndPassThrough() {
        var input = coordinator(); _ = activate(&input)
        let result = input.unexpectedInput()
        XCTAssertEqual(result.decision, .resetAndPassThrough); XCTAssertNil(input.machine.active); XCTAssertTrue(result.effects.contains(.dismissOverlay))
    }

    func assertTapDisableFailsOpen(file: StaticString = #filePath, line: UInt = #line) {
        var input = coordinator(); _ = activate(&input); let disabled = input.tapDisabled()
        XCTAssertEqual(disabled.decision, .resetAndPassThrough, file: file, line: line); XCTAssertNil(input.machine.active, file: file, line: line)
        XCTAssertFalse(input.overlayVisible, file: file, line: line); XCTAssertFalse(input.targetReady, file: file, line: line); XCTAssertFalse(input.tapHealthy, file: file, line: line)
    }
    func testTapTimeoutClearsStateTargetAndOverlay() { assertTapDisableFailsOpen() }
    func testTapUserInputDisableClearsStateTargetAndOverlay() { assertTapDisableFailsOpen() }

    func testFailedTapReenableRemainsPassThrough() {
        var input = coordinator(); _ = activate(&input); _ = input.tapDisabled()
        let recovery = input.tapRecovery(succeeded: false)
        XCTAssertEqual(recovery.decision, .resetAndPassThrough); XCTAssertFalse(input.tapHealthy); XCTAssertTrue(recovery.effects.contains(.notice(.inputTapUnavailable)))
        let event = input.handle(.keyDown(.keypad7), authorized: true, tapIsHealthy: false, captureTarget: { _ in XCTFail(); return false }, targetIsValid: { XCTFail(); return false })
        XCTAssertEqual(event.decision, .resetAndPassThrough)
    }

    func testSuccessfulTapRecoveryNeverResumesPartialGesture() {
        var input = coordinator(); _ = activate(&input)
        _ = input.handle(.keyDown(.keypad7), authorized: true, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { true })
        _ = input.tapDisabled(); XCTAssertEqual(input.tapRecovery(succeeded: true), .init(.passThrough)); XCTAssertNil(input.machine.active)
        XCTAssertEqual(input.handle(.keyDown(.keypad9), authorized: true, tapIsHealthy: true, captureTarget: { _ in XCTFail(); return false }, targetIsValid: { XCTFail(); return false }).decision, .passThrough)
    }

    func testCancellationImmediatelyBypassesWithInvalidTargetAndPassesShortcutThrough() {
        var input = coordinator(); _ = activate(&input)
        let cancel = input.handle(.flags(chord.union([.rightCommand])), authorized: true, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { false })
        XCTAssertEqual(cancel.decision, .passThrough); XCTAssertTrue(cancel.effects.contains(.cancelOverlay)); XCTAssertTrue(cancel.effects.contains(.dismissOverlay))
        XCTAssertNil(input.machine.active); XCTAssertTrue(input.machine.bypassed); XCTAssertFalse(input.targetReady)
        let shortcut = input.handle(.keyDown(.digit4), authorized: true, tapIsHealthy: true, captureTarget: { _ in XCTFail(); return false }, targetIsValid: { XCTFail(); return false })
        XCTAssertEqual(shortcut.decision, .passThrough)
        _ = input.handle(.flags([]), authorized: true, tapIsHealthy: true, captureTarget: { _ in XCTFail(); return false }, targetIsValid: { XCTFail(); return false })
        XCTAssertTrue(input.machine.bypassed)
        _ = input.handle(.keyUp(.digit4), authorized: true, tapIsHealthy: true, captureTarget: { _ in XCTFail(); return false }, targetIsValid: { XCTFail(); return false })
        XCTAssertFalse(input.machine.bypassed)
    }

    func testModifierEventsAreAlwaysPassedSymmetricallyAndDebounced() {
        var input = coordinator(); XCTAssertEqual(activate(&input).decision, .passThrough)
        for modifiers in [Set([PhysicalModifier.leftCommand]), chord, Set<PhysicalModifier>()] {
            let result = input.handle(.flags(modifiers), authorized: true, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { true })
            XCTAssertNotEqual(result.decision, .consume)
        }
        XCTAssertNil(input.machine.active)
    }

    func testFailureEffectsCannotMutateWindowOrFocusState() {
        var input = coordinator(), operations = 0, state = WindowStateStore()
        let id = WindowID(pid: 1, token: 1), focus = WMRect(x: 5, y: 6, width: 7, height: 8)
        state.commitFocusAction(.expand(.init(restoreFrame: focus, displayID: 1)), for: id); _ = activate(&input)
        _ = input.handle(.keyDown(.keypad7), authorized: true, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { XCTFail(); return false })
        let result = input.handle(.flags([]), authorized: true, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { false })
        for effect in result.effects { if case .commit = effect { operations += 1 } }
        XCTAssertEqual(operations, 0); XCTAssertEqual(state.focusState(for: id)?.restoreFrame, focus)
    }

    func testShutdownClearsStateAndLeavesTapUnhealthy() {
        var input = coordinator(); _ = activate(&input)
        let result = input.shutdown()
        XCTAssertEqual(result.decision, .resetAndPassThrough); XCTAssertFalse(input.tapHealthy); XCTAssertNil(input.machine.active); XCTAssertFalse(input.overlayVisible); XCTAssertFalse(input.targetReady)
    }

    func testSuppressionOccursOnlyInsideValidArmedGesture() {
        var input = coordinator()
        XCTAssertEqual(input.handle(.keyDown(.keypad7), authorized: true, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { true }).decision, .passThrough)
        XCTAssertEqual(activate(&input).decision, .passThrough)
        XCTAssertEqual(input.handle(.keyDown(.keypad7), authorized: true, tapIsHealthy: true, captureTarget: { _ in true }, targetIsValid: { true }).decision, .consume)
    }
}

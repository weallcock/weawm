import XCTest
@testable import WeaWMCore

final class DeferredInputEffectsTests: XCTestCase {
    private func coordinator() -> InputSafetyCoordinator {
        InputSafetyCoordinator(machine: GestureMachine(
            quartersChord: [.leftCommand, .leftOption], thirdsChord: [.leftCommand, .leftControl],
            cancel: .rightCommand, keypad: AppConfiguration.default.keypad, compact: AppConfiguration.default.compact
        ))
    }

    func testTwoGesturesBeforeDrainKeepTheirOwnTargets() {
        var input = coordinator()
        var queue = DeferredInputEffects<String>()
        var batches: [DeferredInputEffects<String>.Batch] = []
        for target in ["first window", "second window"] {
            for event in [GestureEvent.flags([.leftCommand, .leftOption]), .keyDown(.keypad7), .keyUp(.keypad7), .flags([])] {
                let result = input.handle(event, authorized: true, tapIsHealthy: true, captureTarget: { _ in
                    queue.target = target
                    return true
                }, targetIsValid: { queue.target != nil })
                batches.append(queue.prepare(result))
            }
            XCTAssertNil(queue.target, "Release must happen before the next event captures a target")
        }
        var committed: [String] = []
        for batch in batches where queue.isCurrent(batch) {
            for effect in batch.result.effects {
                if case .commit = effect { committed.append(batch.target!) }
            }
        }
        XCTAssertEqual(committed, ["first window", "second window"])
    }

    func testOldReleaseCannotClearNewCapture() {
        var queue = DeferredInputEffects<String>()
        queue.target = "first"
        let old = queue.prepare(.init(.passThrough, [.commit(.quarters, [.cell(7)]), .dismissOverlay, .releaseTarget]))
        queue.target = "second"
        XCTAssertTrue(queue.isCurrent(old))
        XCTAssertEqual(old.target, "first")
        XCTAssertEqual(queue.target, "second")
    }

    func testTapResetInvalidatesQueuedCommitAndOverlayBeforeRecovery() {
        var input = coordinator()
        var queue = DeferredInputEffects<String>()
        queue.target = "old"
        let overlay = queue.prepare(.init(.passThrough, [.showOverlay(.quarters)]))
        let commit = queue.prepare(.init(.passThrough, [.commit(.quarters, [.cell(7)]), .releaseTarget]))
        let reset = queue.prepare(input.tapDisabled())
        _ = input.tapRecovery(succeeded: true)
        queue.target = "new"
        XCTAssertFalse(queue.isCurrent(overlay))
        XCTAssertFalse(queue.isCurrent(commit))
        XCTAssertTrue(queue.isCurrent(reset))
        XCTAssertEqual(queue.target, "new")
    }

    func testReloadShutdownAndAbandonDiscardQueuedWork() {
        for result in [coordinator().shutdownResult(), InputResult(.resetAndPassThrough, [.dismissOverlay, .releaseTarget])] {
            var queue = DeferredInputEffects<String>()
            queue.target = "old"
            let pending = queue.prepare(.init(.passThrough, [.commit(.quarters, [.cell(7)])]))
            queue.invalidate()
            let cleanup = queue.prepare(result)
            XCTAssertFalse(queue.isCurrent(pending))
            XCTAssertTrue(queue.isCurrent(cleanup))
            XCTAssertNil(queue.target)
        }
    }
}

private extension InputSafetyCoordinator {
    func shutdownResult() -> InputResult {
        var copy = self
        return copy.shutdown()
    }
}

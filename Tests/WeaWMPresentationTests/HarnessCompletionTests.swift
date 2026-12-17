#if DEBUG || WEAWM_DIAGNOSTICS
import AppKit
import XCTest
import WeaWMCore
@testable import WeaWM

@MainActor
private final class MutationHistory { var frames: [String] = [] }

final class HarnessCompletionTests: XCTestCase {
    @MainActor
    func testAcknowledgementWaitsForEarlierDeferredMutation() async {
        let completed = expectation(description: "completion after final mutation")
        let history = MutationHistory()
        DispatchQueue.main.async {
            // The first matching frame is only an intermediate result.
            history.frames.append("intermediate")
            history.frames.append("final")
        }
        let consumed = KeyboardTap.consumeCompletionMarker(type: .flagsChanged, tag: HarnessCompletion.encode(42)) { token in
            MainActor.assumeIsolated {
                XCTAssertEqual(token, 42)
                XCTAssertEqual(history.frames, ["intermediate", "final"])
                completed.fulfill()
            }
        }
        XCTAssertTrue(consumed)
        XCTAssertTrue(history.frames.isEmpty, "Completion must not run inline in the tap callback")
        await fulfillment(of: [completed], timeout: 2)
    }

    func testOrdinaryInputAndGestureTagsAreNotCompletionMarkers() {
        let unexpected: @Sendable (UInt32) -> Void = { _ in XCTFail("Ordinary input must not acknowledge") }
        XCTAssertFalse(KeyboardTap.consumeCompletionMarker(type: .flagsChanged, tag: 0, acknowledge: unexpected))
        XCTAssertFalse(KeyboardTap.consumeCompletionMarker(type: .flagsChanged, tag: DiagnosticEventTag.encode(42), acknowledge: unexpected))
        XCTAssertFalse(KeyboardTap.consumeCompletionMarker(type: .keyDown, tag: HarnessCompletion.encode(42), acknowledge: unexpected))
        for token: UInt32 in [0, 42, .max] {
            XCTAssertEqual(HarnessCompletion.decode(HarnessCompletion.encode(token)), token)
            XCTAssertNil(DiagnosticEventTag.decode(HarnessCompletion.encode(token)))
        }
    }
}
#endif

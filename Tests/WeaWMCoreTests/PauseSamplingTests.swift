import XCTest
@testable import WeaWMCore

final class PauseSamplingTests: XCTestCase {
    func testSingleFlightCooldownAndOneSamplePerStall() {
        var gate = PauseSamplingGate()
        XCTAssertFalse(gate.claim(now: 0.24, stalledSince: 0))
        XCTAssertTrue(gate.claim(now: 0.25, stalledSince: 0))
        XCTAssertFalse(gate.claim(now: 70, stalledSince: 69)) // Still running.
        gate.finish()
        XCTAssertFalse(gate.claim(now: 70, stalledSince: 0)) // Same stall.
        XCTAssertFalse(gate.claim(now: 30, stalledSince: 29)) // Cooldown.
        XCTAssertTrue(gate.claim(now: 70, stalledSince: 69))
        gate.finish()
        XCTAssertTrue(gate.claim(now: 130, stalledSince: 129))
    }
    func testSampleCaptureRemainsBoundedWhileDrainingFurtherOutput() {
        var buffer = PauseSampleBuffer(limit: 8)
        buffer.append(Data("abcd".utf8))
        buffer.append(Data("efghij".utf8))
        buffer.append(Data(repeating: 120, count: 10000))
        XCTAssertEqual(buffer.data, Data("abcdefgh".utf8))
        XCTAssertTrue(buffer.truncated)
    }
}

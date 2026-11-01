import XCTest
@testable import WeaWMCore

final class PlacementTestPacingTests: XCTestCase {
    func testExplicitZeroDelaysDisableAllPacing() {
        let timing = PlacementTestTiming(keyDelay: 0, settling: 0, idle: 0...0)
        XCTAssertFalse(timing.hasPacing)
        XCTAssertEqual(timing.keyIntervalMilliseconds, 0)
        XCTAssertEqual(timing.settlingMilliseconds, 0)
        XCTAssertEqual(timing.idleMilliseconds(randomValue: .max), 0)
    }
    func testOverridesPreserveUnspecifiedDefaultsAndApplyToStressPreset() {
        let partial = PlacementTestTiming(keyDelay: 50)
        XCTAssertEqual(partial.keyIntervalMilliseconds, 50)
        XCTAssertEqual(partial.settlingMilliseconds, 250)
        XCTAssertEqual(partial.idleRange, 1500...2500)
        let stress = PlacementTestTiming(mode: .stress, idle: 2000...2000)
        XCTAssertEqual(stress.keyIntervalMilliseconds, 0)
        XCTAssertEqual(stress.idleMilliseconds(randomValue: .max), 2000)
        XCTAssertTrue(stress.hasPacing)
    }
    func testIdleParsingSupportsFixedAndSeededRangesAndRejectsInvalidValues() {
        XCTAssertEqual(PlacementTestTiming.parseIdle("0"), 0...0)
        XCTAssertEqual(PlacementTestTiming.parseIdle("2000"), 2000...2000)
        XCTAssertEqual(PlacementTestTiming.parseIdle("1000-3000"), 1000...3000)
        for invalid in ["", "-1", "2-1", "1-", "1-2-3", "abc", "3600001", "0-3600001"] {
            XCTAssertNil(PlacementTestTiming.parseIdle(invalid), invalid)
        }
    }

    func testPacedIntervalsStayWithinHumanScaleAndAreReproducible() {
        for value: UInt64 in [0, 1, 500, 1000, 1001, .max] {
            let delay = PlacementTestPacing.paced.idleMilliseconds(randomValue: value)
            XCTAssertTrue((1500...2500).contains(delay))
            XCTAssertEqual(delay, PlacementTestPacing.paced.idleMilliseconds(randomValue: value))
        }
        XCTAssertEqual(PlacementTestPacing.paced.keyIntervalMilliseconds, 35)
        XCTAssertEqual(PlacementTestPacing.paced.settlingMilliseconds, 250)
    }
    func testStressRetainsUnpacedTransitionsAndNoSettlingDelay() {
        XCTAssertEqual(PlacementTestPacing.stress.keyIntervalMilliseconds, 0)
        XCTAssertEqual(PlacementTestPacing.stress.settlingMilliseconds, 0)
        XCTAssertEqual(PlacementTestPacing.stress.idleMilliseconds(randomValue: .max), 0)
    }
}

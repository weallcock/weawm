import XCTest
@testable import WeaWMCore

final class FocusExerciseTests: XCTestCase {
    func testCoverageContainsBothModesAndMappingsForEveryFocusScenario() {
        let cases = FocusExercise.all(windowCount: 20)
        XCTAssertEqual(cases.count, 20)
        XCTAssertEqual(Set(cases.map(\.name)).count, 20)
        for mode in [LayoutMode.quarters, .thirds] {
            for mapping in TestKeyboardMapping.allCases {
                XCTAssertEqual(Set(cases.filter { $0.mode == mode && $0.mapping == mapping }.map { $0.scenario.rawValue }),
                               Set(FocusScenario.allCases.map(\.rawValue)))
            }
        }
    }
    func testSingleWindowOmitsOnlyTheTwoWindowScenarios() {
        let cases = FocusExercise.all(windowCount: 1)
        XCTAssertEqual(cases.count, 12)
        XCTAssertFalse(cases.contains { $0.scenario.requiresSecondWindow })
        XCTAssertTrue(cases.contains { $0.scenario == .roundTrip })
        XCTAssertTrue(cases.contains { $0.scenario == .placementClearsFocus })
    }
}

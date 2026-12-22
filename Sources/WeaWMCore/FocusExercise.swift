public enum TestKeyboardMapping: String, CaseIterable, Sendable { case compact, keypad }
public enum FocusScenario: String, CaseIterable, Sendable {
    case roundTrip, interleaved, coincident, manualResize, placementClearsFocus
    public var requiresSecondWindow: Bool { self == .interleaved || self == .coincident }
}
public struct FocusExercise: Sendable {
    public let mode: LayoutMode
    public let mapping: TestKeyboardMapping
    public let scenario: FocusScenario
    public var name: String { "focus:\(mode.rawValue):\(mapping.rawValue):\(scenario.rawValue)" }
    public static func all(windowCount: Int) -> [Self] {
        [LayoutMode.quarters, .thirds].flatMap { mode in
            TestKeyboardMapping.allCases.flatMap { mapping in
                FocusScenario.allCases.filter { windowCount >= 2 || !$0.requiresSecondWindow }.map {
                    Self(mode: mode, mapping: mapping, scenario: $0)
                }
            }
        }
    }
}

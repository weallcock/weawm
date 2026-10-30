/// Correlates harness-generated gestures without recording physical key identities.
public enum DiagnosticEventTag {
    private static let prefix: UInt64 = 0x5745415700000000
    public static func encode(_ sequence: UInt32) -> Int64 { Int64(bitPattern: prefix | UInt64(sequence)) }
    public static func decode(_ value: Int64) -> UInt32? {
        let bits = UInt64(bitPattern: value)
        guard bits & 0xffffffff00000000 == prefix else { return nil }
        return UInt32(truncatingIfNeeded: bits)
    }
}

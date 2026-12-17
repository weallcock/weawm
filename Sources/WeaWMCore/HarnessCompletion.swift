/// A neutral event marker used as a FIFO barrier after harness keyboard input.
/// It is distinct from gesture correlation tags and never enters the gesture machine.
public enum HarnessCompletion {
    private static let prefix: UInt64 = 0x574D424100000000
    public static func encode(_ token: UInt32) -> Int64 { Int64(bitPattern: prefix | UInt64(token)) }
    #if DEBUG || WEAWM_DIAGNOSTICS
    public static let notification = "com.allcock.WeaWM.harness-completed"
    public static func decode(_ value: Int64) -> UInt32? {
        let bits = UInt64(bitPattern: value)
        guard bits & 0xffffffff00000000 == prefix else { return nil }
        return UInt32(truncatingIfNeeded: bits)
    }
    #endif
}

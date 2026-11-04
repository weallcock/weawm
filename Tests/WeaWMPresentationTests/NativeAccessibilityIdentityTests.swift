import ApplicationServices
import XCTest
import WeaWMCore

final class NativeAccessibilityIdentityTests: XCTestCase {
    func testDistinctAXReferencesUseCoreFoundationEqualityWithoutHashes() throws {
        let pid = ProcessInfo.processInfo.processIdentifier
        let first = AXUIElementCreateApplication(pid)
        let second = AXUIElementCreateApplication(pid)
        XCTAssertTrue(CFEqual(first, second))
        var store = NativeWindowIdentityStore<AXUIElement>()
        let process = WindowProcessIdentity(pid: pid, startedSeconds: 1, startedMicroseconds: 0)
        let original = try store.resolve(first, process: process, areEqual: { CFEqual($0, $1) })
        let lookup = try store.resolve(second, process: process, areEqual: { CFEqual($0, $1) })
        XCTAssertEqual(original.id, lookup.id)
        XCTAssertFalse(lookup.isNew)
    }
}

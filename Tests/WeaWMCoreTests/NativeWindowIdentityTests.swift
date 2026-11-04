import XCTest
@testable import WeaWMCore

final class NativeWindowIdentityTests: XCTestCase {
    private struct Reference: Hashable {
        let nativeID: Int
        let frame: WMRect
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.nativeID == rhs.nativeID }
        func hash(into hasher: inout Hasher) { hasher.combine(0) } // Deliberate collisions.
    }
    private let process = WindowProcessIdentity(pid: 42, startedSeconds: 100, startedMicroseconds: 1)
    private let original = WMRect(x: 5, y: 6, width: 300, height: 200)
    private let expanded = WMRect(x: 0, y: 0, width: 1200, height: 800)

    func testFreshReferencesAndChangedGeometryKeepNativeIdentity() throws {
        var store = NativeWindowIdentityStore<Reference>()
        let first = try store.resolve(.init(nativeID: 7, frame: original), process: process, areEqual: ==)
        let later = try store.resolve(.init(nativeID: 7, frame: expanded), process: process, areEqual: ==)
        XCTAssertEqual(first.id, later.id)
        XCTAssertTrue(first.isNew); XCTAssertFalse(later.isNew)
        XCTAssertEqual(store.count, 1)
    }
    func testCoincidentWindowsAndHashCollisionsNeverShareRestoreState() throws {
        var identities = NativeWindowIdentityStore<Reference>()
        var states = WindowStateStore()
        let a = try identities.resolve(.init(nativeID: 1, frame: expanded), process: process, areEqual: ==).id
        let b = try identities.resolve(.init(nativeID: 2, frame: expanded), process: process, areEqual: ==).id
        XCTAssertNotEqual(a, b)
        let otherFrame = WMRect(x: 400, y: 20, width: 500, height: 400)
        states.commitFocusAction(.expand(.init(restoreFrame: original, displayID: 1)), for: a)
        states.commitFocusAction(.expand(.init(restoreFrame: otherFrame, displayID: 1)), for: b)
        states.clearFocus(for: b)
        let again = try identities.resolve(.init(nativeID: 1, frame: expanded), process: process, areEqual: ==).id
        XCTAssertEqual(states.preparedFocusAction(for: again, currentFrame: expanded, displayID: 1),
                       .restore(.init(restoreFrame: original, displayID: 1)))
        XCTAssertNil(states.focusState(for: b))
    }
    func testClosedWindowsAndReusedProcessesReceiveNewTokens() throws {
        var store = NativeWindowIdentityStore<Reference>()
        let reference = Reference(nativeID: 1, frame: original)
        let first = try store.resolve(reference, process: process, areEqual: ==).id
        XCTAssertTrue(store.remove(first))
        let replacement = try store.resolve(reference, process: process, areEqual: ==).id
        XCTAssertNotEqual(first, replacement)
        let reusedPID = WindowProcessIdentity(pid: 42, startedSeconds: 200, startedMicroseconds: 1)
        XCTAssertEqual(store.retireOtherGenerations(than: reusedPID), [replacement])
        let newProcessWindow = try store.resolve(reference, process: reusedPID, areEqual: ==).id
        XCTAssertNotEqual(newProcessWindow, replacement)
        XCTAssertFalse(store.contains(replacement))
        XCTAssertEqual(store.count, 1)
    }
    func testCapacityFailsWithoutEvictingLiveWindowIdentity() throws {
        var store = NativeWindowIdentityStore<Reference>(capacity: 1)
        let first = try store.resolve(.init(nativeID: 1, frame: original), process: process, areEqual: ==).id
        XCTAssertThrowsError(try store.resolve(.init(nativeID: 2, frame: original), process: process, areEqual: ==))
        XCTAssertEqual(try store.resolve(.init(nativeID: 1, frame: expanded), process: process, areEqual: ==).id, first)
        XCTAssertEqual(store.count, 1)
    }
}

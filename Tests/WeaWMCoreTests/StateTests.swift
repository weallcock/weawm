import XCTest
@testable import WeaWMCore

final class StateTests: XCTestCase {
    func testShrinkBeforeMovePreventsTheObservedDisplaySpill() {
        // Captured failure: moving 1703x696 to a region 850x346 at the
        // bottom of the upper display temporarily crossed onto the laptop.
        let size = PlacementFramePolicy.sizeBeforeMove(
            current: .init(width: 1703, height: 696), desired: .init(width: 850, height: 346))
        XCTAssertEqual(size, .init(width: 850, height: 346))
        let mixed = PlacementFramePolicy.sizeBeforeMove(
            current: .init(width: 500, height: 696), desired: .init(width: 850, height: 346))
        XCTAssertEqual(mixed, .init(width: 500, height: 346))
        XCTAssertEqual(PlacementFramePolicy.sizeBeforeMove(
            current: .init(width: 500, height: 300), desired: .init(width: 850, height: 346)),
            .init(width: 500, height: 300))
    }

    func testPlacementMovesBeforeResizeThenRetriesInReverseOrder() {
        XCTAssertEqual(PlacementFramePolicy.mutationOrders, [.positionThenSize, .sizeThenPosition])
    }
    func testFocusStateIsIndependentAcrossWindows() {
        var state = WindowStateStore()
        let firstWindow = WindowID(pid: 1, token: 1), secondWindow = WindowID(pid: 1, token: 2)
        let firstFrame = WMRect(x: 5, y: 6, width: 7, height: 8)
        state.commitFocusAction(.expand(.init(restoreFrame: firstFrame, displayID: 2)), for: firstWindow)

        let action = state.preparedFocusAction(
            for: firstWindow,
            currentFrame: WMRect(x: 9, y: 9, width: 9, height: 9),
            displayID: 3
        )
        XCTAssertEqual(action, .restore(.init(restoreFrame: firstFrame, displayID: 2)))
        XCTAssertNil(state.focusState(for: secondWindow))
    }

    func testOrdinaryPlacementClearsFocusAndStaleRemoval() {
        var state = WindowStateStore()
        let id = WindowID(pid: 1, token: 1)
        state.commitFocusAction(.expand(.init(restoreFrame: WMRect(x: 0, y: 0, width: 1, height: 1), displayID: 1)), for: id)
        state.clearFocus(for: id)
        XCTAssertNil(state.focusState(for: id))

        state.commitFocusAction(.expand(.init(restoreFrame: WMRect(x: 1, y: 1, width: 2, height: 2), displayID: 1)), for: id)
        state.remove(id)
        XCTAssertNil(state.focusState(for: id))
    }

    func testEquivalentWindowIdentityRestoresAcrossLookups() {
        var state = WindowStateStore()
        let first = WindowID(pid: 42, token: 99), laterLookup = WindowID(pid: 42, token: 99)
        let frame = WMRect(x: 10, y: 20, width: 300, height: 400)
        state.commitFocusAction(.expand(.init(restoreFrame: frame, displayID: 1)), for: first)

        let action = state.preparedFocusAction(
            for: laterLookup,
            currentFrame: WMRect(x: 0, y: 0, width: 1, height: 1),
            displayID: 2
        )
        XCTAssertEqual(action, .restore(.init(restoreFrame: frame, displayID: 1)))
    }
    func testEveryCornerFocusesAndRestoresItsExactFrame() throws {
        let usable = WMRect(x: -1000, y: 100, width: 1200, height: 800), focused = try usable.inset(2), id = WindowID(pid: 42, token: 7)
        for digit in [1, 3, 7, 9] {
            guard case .placement(let cells) = QuartersMode.resolve([.cell(digit)]) else { return XCTFail("Expected corner \(digit)") }
            let corner = try GridGeometry.region(in: usable, columns: 2, rows: 2, cells: GridGeometry.flippedRows(cells, rows: 2), padding: 2)
            var state = WindowStateStore()
            let expand = state.preparedFocusAction(for: id, currentFrame: corner, displayID: 1)
            XCTAssertEqual(expand, .expand(.init(restoreFrame: corner, displayID: 1))); XCTAssertEqual(FocusFramePolicy.mutationOrder(for: expand), .positionThenSize)
            state.commitFocusAction(expand, for: id)
            XCTAssertEqual(focused, WMRect(x: -998, y: 102, width: 1196, height: 796))
            let restore = state.preparedFocusAction(for: id, currentFrame: focused, displayID: 1)
            XCTAssertEqual(restore, .restore(.init(restoreFrame: corner, displayID: 1))); XCTAssertEqual(FocusFramePolicy.mutationOrder(for: restore), .sizeThenPosition)
            state.commitFocusAction(restore, for: id)
            XCTAssertNil(state.focusState(for: id))
        }
    }
    func testPreparedFocusActionDoesNotMutateUntilCommitted() {
        let id=WindowID(pid:7,token:8), original=WMRect(x:1,y:2,width:300,height:200); var state=WindowStateStore()
        let expand=state.preparedFocusAction(for:id,currentFrame:original,displayID:3); XCTAssertNil(state.focusState(for:id))
        state.commitFocusAction(expand,for:id); XCTAssertEqual(state.focusState(for:id)?.restoreFrame,original)
        let restore=state.preparedFocusAction(for:id,currentFrame:WMRect(x:0,y:0,width:900,height:700),displayID:3); XCTAssertEqual(state.focusState(for:id)?.restoreFrame,original)
        XCTAssertEqual(restore,.restore(.init(restoreFrame:original,displayID:3)))
        state.commitFocusAction(restore,for:id); XCTAssertNil(state.focusState(for:id))
    }
}

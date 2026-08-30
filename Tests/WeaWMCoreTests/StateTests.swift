import XCTest
@testable import WeaWMCore

final class StateTests: XCTestCase {
    func testPlacementMovesBeforeResizeAndRetriesOnce() {
        XCTAssertEqual(PlacementFramePolicy.mutationOrder, .positionThenSize)
        XCTAssertEqual(PlacementFramePolicy.maximumAttempts, 2)
    }
    func testFocusAndUndoIndependentAcrossWindows() { var s=WindowStateStore(); let a=WindowID(pid:1,token:1), b=WindowID(pid:1,token:2), original=WMRect(x:1,y:2,width:3,height:4); s.recordPlacement(for:a,previous:original); s.beginFocus(for:a,frame:WMRect(x:5,y:6,width:7,height:8),displayID:2); s.beginFocus(for:a,frame:WMRect(x:9,y:9,width:9,height:9),displayID:3); XCTAssertEqual(s.undoFrame(for:a),original); XCTAssertEqual(s.takeFocusRestore(for:a)?.restoreFrame,WMRect(x:5,y:6,width:7,height:8)); XCTAssertNil(s.undoFrame(for:b)) }
    func testOrdinaryPlacementClearsFocusAndStaleRemoval() { var s=WindowStateStore(); let id=WindowID(pid:1,token:1); s.beginFocus(for:id,frame:WMRect(x:0,y:0,width:1,height:1),displayID:1); s.recordPlacement(for:id,previous:WMRect(x:1,y:1,width:2,height:2)); XCTAssertNil(s.focusState(for:id)); s.remove(id); XCTAssertNil(s.undoFrame(for:id)) }
    func testEquivalentWindowIdentityRestoresAcrossLookups() { var s=WindowStateStore(); let first=WindowID(pid:42,token:99), laterLookup=WindowID(pid:42,token:99), frame=WMRect(x:10,y:20,width:300,height:400); s.beginFocus(for:first,frame:frame,displayID:1); XCTAssertEqual(s.takeFocusRestore(for:laterLookup)?.restoreFrame,frame) }
    func testEveryCornerFocusesAndRestoresItsExactFrame() throws {
        let usable = WMRect(x: -1000, y: 100, width: 1200, height: 800), focused = try usable.inset(2), id = WindowID(pid: 42, token: 7)
        for digit in [1, 3, 7, 9] {
            guard case .placement(let cells) = HalfMode.resolve([.cell(digit)]) else { return XCTFail("Expected corner \(digit)") }
            let corner = try GridGeometry.region(in: usable, columns: 2, rows: 2, cells: GridGeometry.flippedRows(cells, rows: 2), padding: 2)
            var state = WindowStateStore()
            let expand = state.toggleFocus(for: id, currentFrame: corner, displayID: 1)
            XCTAssertEqual(expand, .expand(.init(restoreFrame: corner, displayID: 1))); XCTAssertEqual(FocusFramePolicy.mutationOrder(for: expand), .positionThenSize)
            XCTAssertEqual(focused, WMRect(x: -998, y: 102, width: 1196, height: 796))
            let restore = state.toggleFocus(for: id, currentFrame: focused, displayID: 1)
            XCTAssertEqual(restore, .restore(.init(restoreFrame: corner, displayID: 1))); XCTAssertEqual(FocusFramePolicy.mutationOrder(for: restore), .sizeThenPosition)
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

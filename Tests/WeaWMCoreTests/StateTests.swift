import XCTest
@testable import WeaWMCore

final class StateTests: XCTestCase {
    func testFocusAndUndoIndependentAcrossWindows() { var s=WindowStateStore(); let a=WindowID(pid:1,token:1), b=WindowID(pid:1,token:2), original=WMRect(x:1,y:2,width:3,height:4); s.recordPlacement(for:a,previous:original); s.beginFocus(for:a,frame:WMRect(x:5,y:6,width:7,height:8),displayID:2); s.beginFocus(for:a,frame:WMRect(x:9,y:9,width:9,height:9),displayID:3); XCTAssertEqual(s.undoFrame(for:a),original); XCTAssertEqual(s.takeFocusRestore(for:a)?.restoreFrame,WMRect(x:5,y:6,width:7,height:8)); XCTAssertNil(s.undoFrame(for:b)) }
    func testOrdinaryPlacementClearsFocusAndStaleRemoval() { var s=WindowStateStore(); let id=WindowID(pid:1,token:1); s.beginFocus(for:id,frame:WMRect(x:0,y:0,width:1,height:1),displayID:1); s.recordPlacement(for:id,previous:WMRect(x:1,y:1,width:2,height:2)); XCTAssertNil(s.focusState(for:id)); s.remove(id); XCTAssertNil(s.undoFrame(for:id)) }
    func testEquivalentWindowIdentityRestoresAcrossLookups() { var s=WindowStateStore(); let first=WindowID(pid:42,token:99), laterLookup=WindowID(pid:42,token:99), frame=WMRect(x:10,y:20,width:300,height:400); s.beginFocus(for:first,frame:frame,displayID:1); XCTAssertEqual(s.takeFocusRestore(for:laterLookup)?.restoreFrame,frame) }
}

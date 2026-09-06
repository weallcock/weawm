import XCTest
@testable import WeaWMCore

final class ConfigurationTests: XCTestCase {
    func testDefaultLoadsAndMappingsDistinct() throws { let c=try ConfigurationParser.parse(AppConfiguration.defaultTOML); XCTAssertEqual(c,.default); XCTAssertEqual(c.keypad.cells[1],.keypad1); XCTAssertEqual(c.compact.cells[1],.digit1); XCTAssertEqual(c.keypad.focusSize,.keypad0); XCTAssertEqual(c.compact.focusSize,.digit0) }
    func testInvalidValues() { for edit in [("padding = 2","padding = -1"),("cell2 = \"keypad2\"","cell2 = \"keypad1\""),("cell9 = \"digit9\"","cell9 = \"wat\""),("cell9 = \"digit9\"","")] { XCTAssertThrowsError(try ConfigurationParser.parse(AppConfiguration.defaultTOML.replacingOccurrences(of:edit.0,with:edit.1))) } }
    func testGenericCommandCancelConflict() { let text=AppConfiguration.defaultTOML.replacingOccurrences(of:"[\"leftCommand\", \"leftOption\"]",with:"[\"command\", \"leftOption\"]"); XCTAssertThrowsError(try ConfigurationParser.parse(text)) }
    func testFocusSizeCannotConflictWithAnyGridCell() { let text=AppConfiguration.defaultTOML.replacingOccurrences(of:"focus_size = \"keypad0\"",with:"focus_size = \"keypad5\""); XCTAssertThrowsError(try ConfigurationParser.parse(text)) }
    func testAtomicReloadAndDefaultCreation() throws { let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); let url=root.appendingPathComponent("config.toml"); let manager=try ConfigurationManager(url:url); XCTAssertTrue(FileManager.default.fileExists(atPath:url.path)); try "padding = -1".write(to:url,atomically:true,encoding:.utf8); XCTAssertThrowsError(try manager.reload()); XCTAssertEqual(manager.active,.default); try? FileManager.default.removeItem(at:root) }
}

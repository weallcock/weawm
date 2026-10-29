import XCTest
@testable import WeaWMCore

final class BoundedReportTests: XCTestCase {
    func testRepeatedRotationKeepsOnlyTwoBoundedSegmentsAndFinalResult() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("run.log")
        let report = BoundedReport(url: url, limit: 128)
        for index in 0..<100 { try report.append("PASS iteration=\(index)", continuation: "CONTINUE seed=12345") }
        try report.append("STOP seed=12345 completed=100 reason=mouse click", continuation: "CONTINUE seed=12345")
        report.close()
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        XCTAssertEqual(Set(files.map(\.lastPathComponent)), ["run.log", "run.log.previous"])
        for file in files { XCTAssertLessThanOrEqual(try Data(contentsOf: file).count, 128) }
        let current = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(current.hasPrefix("CONTINUE seed=12345"))
        XCTAssertTrue(current.contains("STOP seed=12345 completed=100 reason=mouse click"))
    }

    func testOversizedEntryFailsWithoutCreatingUnboundedFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let report = BoundedReport(url: url, limit: 32)
        XCTAssertThrowsError(try report.append(String(repeating: "x", count: 100), continuation: "CONTINUE"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}

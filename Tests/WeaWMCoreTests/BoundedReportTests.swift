import XCTest
@testable import WeaWMCore

final class BoundedReportTests: XCTestCase {
    func testUnsafeReportDirectoriesAreRejected() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let directory = root.appendingPathComponent("reports")
        try PrivateFile.prepareDiagnosticDirectory(directory)
        for folder in [root, directory] {
            XCTAssertEqual(try fm.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int, 0o700)
        }
        let link = root.appendingPathComponent("link")
        try fm.createSymbolicLink(at: link, withDestinationURL: directory)
        let linked = BoundedReport(url: link.appendingPathComponent("report"))
        XCTAssertThrowsError(try linked.append("unsafe", continuation: ""))
        let report = BoundedReport(url: directory.appendingPathComponent("report"))
        try report.append("safe", continuation: "")
        for mode in [0o720, 0o702] {
            try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: directory.path)
            XCTAssertThrowsError(try report.append("unsafe", continuation: ""))
        }
    }

    func testFailedExclusiveRenameLeavesNoTemporaryFile() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        try PrivateFile.prepareDiagnosticDirectory(root)
        let url = root.appendingPathComponent("existing")
        try PrivateFile.create(at: url, contents: Data()).close()
        XCTAssertThrowsError(try PrivateFile.create(at: url, contents: Data(), replace: false))
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: root.path), ["existing"])
    }

    func testReportReplacesSymlinkWithoutWritingThroughIt() throws {
        let fm = FileManager.default
        let directory = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: directory) }
        let url = directory.appendingPathComponent("report")
        let report = BoundedReport(url: url)
        try report.append("original", continuation: "")
        report.close()
        XCTAssertEqual(try fm.attributesOfItem(atPath: directory.path)[.posixPermissions] as? Int, 0o700)
        let target = directory.appendingPathComponent("target")
        try fm.moveItem(at: url, to: target)
        try fm.createSymbolicLink(at: url, withDestinationURL: target)
        try report.append("new", continuation: "")
        report.close()
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "original\n")
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "new\n")
    }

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
        for file in files {
            XCTAssertLessThanOrEqual(try Data(contentsOf: file).count, 128)
            XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int, 0o600)
        }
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

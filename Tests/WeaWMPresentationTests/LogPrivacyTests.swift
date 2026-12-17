import XCTest

final class LogPrivacyTests: XCTestCase {
    // Source denylist, not type analysis. Follow multiline calls and check the
    // input names used by the tap and controller. Only eventKind may see event.
    func testNoRawInputInLogs() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/WeaWM")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        let sink = #"\b(?:logger\.\w+|diagnostics\??\.\w+|record|diagnosticHandler\??|log)\s*\("#
        let raw = #"(?i)\\\([^"\\]*\b(?:\w*event|\w*key(?:code)?|code)\b"#
        var scanned = 0
        for case let file as URL in files where file.pathExtension == "swift" {
            scanned += 1
            let source = try String(contentsOf: file, encoding: .utf8)
            // Also catch events described before being passed to a logging call.
            let described = #"(?i)\bString\s*\(\s*describing:\s*(?:\w+\.)*\w*event\b"#
            XCTAssertNil(source.range(of: described, options: .regularExpression), file.lastPathComponent)
            var rest = source[...]
            while let start = rest.range(of: sink, options: .regularExpression) {
                rest = rest[start.upperBound...]
                var depth = 1
                let call = rest.prefix { character in
                    if character == "(" { depth += 1 }
                    if character == ")" { depth -= 1 }
                    return depth > 0
                }
                let message = call.replacingOccurrences(of: "Self.eventKind(event)", with: "kind")
                XCTAssertNil(message.range(of: raw, options: .regularExpression), "\(file.lastPathComponent): \(call)")
            }
        }
        XCTAssertGreaterThan(scanned, 0)
    }
}

import Foundation

public struct AppConfiguration: Equatable, Sendable {
    public var quartersModifiers: Set<PhysicalModifier>
    public var thirdsModifiers: Set<PhysicalModifier>
    public var cancelKey: PhysicalKey
    public var keypad: KeyMapping
    public var compact: KeyMapping
    public var padding: Double
    public var overlayEnabled: Bool
    public var hudEnabled: Bool
    public static let defaultCellsKeypad = Dictionary(uniqueKeysWithValues: (1...9).map { ($0, PhysicalKey(rawValue: "keypad\($0)")!) })
    public static let defaultCellsCompact = Dictionary(uniqueKeysWithValues: (1...9).map { ($0, PhysicalKey(rawValue: "digit\($0)")!) })
    public static let `default` = AppConfiguration(
        quartersModifiers: [.leftCommand, .leftOption], thirdsModifiers: [.leftCommand, .leftControl], cancelKey: .rightCommand,
        keypad: .init(cells: defaultCellsKeypad, focusSize: .keypad0),
        compact: .init(cells: defaultCellsCompact, focusSize: .digit0), padding: 2, overlayEnabled: true, hudEnabled: true)
    public static let defaultTOML = """
    # WeaWM configuration. Physical sides matter.
    padding = 2
    overlay_enabled = true
    hud_enabled = true
    cancel_key = "rightCommand"

    [quarters]
    modifiers = ["leftCommand", "leftOption"]

    [thirds]
    modifiers = ["leftCommand", "leftControl"]

    [keypad]
    focus_size = "keypad0"
    cell1 = "keypad1"
    cell2 = "keypad2"
    cell3 = "keypad3"
    cell4 = "keypad4"
    cell5 = "keypad5"
    cell6 = "keypad6"
    cell7 = "keypad7"
    cell8 = "keypad8"
    cell9 = "keypad9"

    [compact]
    focus_size = "digit0"
    cell1 = "digit1"
    cell2 = "digit2"
    cell3 = "digit3"
    cell4 = "digit4"
    cell5 = "digit5"
    cell6 = "digit6"
    cell7 = "digit7"
    cell8 = "digit8"
    cell9 = "digit9"
    """
}

public struct ConfigError: Error, CustomStringConvertible, Equatable {
    public let line: Int?; public let message: String
    public init(_ message: String, line: Int? = nil) { self.message = message; self.line = line }
    public var description: String { line.map { "Line \($0): \(message)" } ?? message }
}

public enum ConfigurationParser {
    public static func parse(_ text: String) throws -> AppConfiguration {
        var values: [String: (String, Int)] = [:], section = ""
        for (offset, raw) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let lineNumber = offset + 1
            let uncommented = raw.firstIndex(of: "#").map { raw[..<$0] } ?? raw[raw.startIndex...]
            let line = uncommented.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                section = String(line.dropFirst().dropLast())
                // Accept configurations generated before the mode was renamed.
                if section == "half" { section = "quarters" }
                continue
            }
            guard let equals = line.firstIndex(of: "=") else { throw ConfigError("Expected key = value.", line: lineNumber) }
            let key = line[..<equals].trimmingCharacters(in: .whitespaces), value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            let path = section.isEmpty ? key : "\(section).\(key)"
            guard values[path] == nil else { throw ConfigError("Duplicate key '\(path)'.", line: lineNumber) }
            values[path] = (value, lineNumber)
        }
        func raw(_ key: String) throws -> (String, Int) { guard let v = values[key] else { throw ConfigError("Missing required key '\(key)'.") }; return v }
        func string(_ key: String) throws -> String { let (v, line) = try raw(key); guard v.count >= 2, v.first == "\"", v.last == "\"" else { throw ConfigError("Expected quoted string for '\(key)'.", line: line) }; return String(v.dropFirst().dropLast()) }
        func boolean(_ key: String) throws -> Bool { let (v, line) = try raw(key); guard let result = Bool(v) else { throw ConfigError("Expected true or false for '\(key)'.", line: line) }; return result }
        func modifiers(_ key: String) throws -> Set<PhysicalModifier> {
            let (v, line) = try raw(key); guard v.first == "[", v.last == "]" else { throw ConfigError("Expected modifier array.", line: line) }
            let names = v.dropFirst().dropLast().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
            let parsed = try names.map { name -> PhysicalModifier in guard let item = PhysicalModifier(rawValue: name) else { throw ConfigError("Unknown modifier '\(name)'.", line: line) }; return item }
            guard !parsed.isEmpty, Set(parsed).count == parsed.count else { throw ConfigError("Activation modifiers must be nonempty and unique.", line: line) }; return Set(parsed)
        }
        func key(_ path: String) throws -> PhysicalKey { let name = try string(path); guard let key = PhysicalKey(rawValue: name) else { throw ConfigError("Unknown key name '\(name)'.", line: try raw(path).1) }; return key }
        func mapping(_ name: String) throws -> KeyMapping {
            var cells: [Int: PhysicalKey] = [:]
            for digit in 1...9 { cells[digit] = try key("\(name).cell\(digit)") }
            let duplicates = Dictionary(grouping: cells.values, by: { $0 }).filter { $0.value.count > 1 }
            guard duplicates.isEmpty else { throw ConfigError("Duplicate cell mapping in [\(name)].") }
            let focus = try key("\(name).focus_size")
            guard !cells.values.contains(focus) else {
                throw ConfigError("Focus-size key conflicts with a grid cell in [\(name)].")
            }
            return .init(cells: cells, focusSize: focus)
        }
        let (paddingText, paddingLine) = try raw("padding"); guard let padding = Double(paddingText), padding >= 0 else { throw ConfigError("Padding must be a nonnegative number.", line: paddingLine) }
        let cancel = try key("cancel_key"), quarters = try modifiers("quarters.modifiers"), thirds = try modifiers("thirds.modifiers")
        if cancel == .rightCommand && (quarters.contains(.command) || thirds.contains(.command) || quarters.contains(.rightCommand) || thirds.contains(.rightCommand)) { throw ConfigError("Right Command cancellation conflicts with a generic/right Command activation modifier.") }
        guard quarters != thirds else { throw ConfigError("Quarters and thirds activation chords must differ.") }
        return .init(quartersModifiers: quarters, thirdsModifiers: thirds, cancelKey: cancel, keypad: try mapping("keypad"), compact: try mapping("compact"), padding: padding, overlayEnabled: try boolean("overlay_enabled"), hudEnabled: try boolean("hud_enabled"))
    }
}

public final class ConfigurationManager: @unchecked Sendable {
    public private(set) var active: AppConfiguration
    public let url: URL
    public init(url: URL, fileManager: FileManager = .default) throws {
        self.url = url
        if !fileManager.fileExists(atPath: url.path) {
            try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
            try PrivateFile.create(at: url, contents: Data(AppConfiguration.defaultTOML.utf8), replace: false).close()
        }
        active = try ConfigurationParser.parse(String(contentsOf: url, encoding: .utf8))
    }
    public init(url: URL, fallback: AppConfiguration) { self.url = url; self.active = fallback }
    @discardableResult public func reload() throws -> AppConfiguration { let candidate = try ConfigurationParser.parse(String(contentsOf: url, encoding: .utf8)); active = candidate; return candidate }
}

import Foundation

/// Keeps the current report and one previous segment within a fixed disk budget.
public final class BoundedReport {
    private let url: URL
    private let limit: UInt64
    private var handle: FileHandle?

    public init(url: URL, limit: UInt64 = 5 * 1024 * 1024) {
        self.url = url
        self.limit = limit
    }

    public func append(_ line: String, continuation: String) throws {
        let data = Data((line + "\n").utf8)
        let header = Data((continuation + "\n").utf8)
        guard UInt64(data.count + header.count) <= limit else {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        if handle == nil {
            try Data().write(to: url, options: .atomic)
            handle = try FileHandle(forWritingTo: url)
        }
        if let current = handle, try current.offset() + UInt64(data.count) > limit {
            try current.close()
            handle = nil
            let previous = url.appendingPathExtension("previous")
            if FileManager.default.fileExists(atPath: previous.path) {
                try FileManager.default.removeItem(at: previous)
            }
            try FileManager.default.moveItem(at: url, to: previous)
            try header.write(to: url, options: .atomic)
            handle = try FileHandle(forWritingTo: url)
            try handle?.seekToEnd()
        }
        try handle?.write(contentsOf: data)
        try handle?.synchronize()
    }

    public func close() { try? handle?.close(); handle = nil }
    deinit { try? handle?.close() }
}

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
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            handle = try PrivateFile.create(at: url, contents: Data())
        }
        if let current = handle, try current.offset() + UInt64(data.count) > limit {
            try current.close()
            handle = nil
            let previous = url.appendingPathExtension("previous")
            guard rename(url.path, previous.path) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            handle = try PrivateFile.create(at: url, contents: header)
        }
        try handle?.write(contentsOf: data)
        try handle?.synchronize()
    }

    public func close() { try? handle?.close(); handle = nil }
    deinit { try? handle?.close() }
}

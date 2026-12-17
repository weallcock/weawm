import Darwin
import Foundation

package enum PrivateFile {
    // Publish a new inode without opening the destination, even during rotation.
    package static func create(at url: URL, contents: Data, replace: Bool = true) throws -> FileHandle {
        let temp = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        let fd = open(temp.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: contents)
            let flags = replace ? 0 : UInt32(RENAME_EXCL)
            guard renamex_np(temp.path, url.path, flags) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            return handle
        } catch {
            try? handle.close()
            unlink(temp.path)
            throw error
        }
    }
}

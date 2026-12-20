import Foundation

/// The log that the user can open from the panel: ~/Library/Logs/Bismon Window Host/host.log. It has logins, starts,
/// stops and warnings; the system log has the rest. Never a password, a key, a window title or a file name.
final class LogFile: @unchecked Sendable {
    static let shared = LogFile()

    static var url: URL {
        Foundation.FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/\(AppIdentity.name)/host.log")
    }

    private static let sizeLimit: UInt64 = 1_000_000

    private let queue = DispatchQueue(label: "\(AppIdentity.bundleID).log", qos: .utility)
    private var handle: FileHandle?

    func write(_ text: String) {
        let date = Date()
        queue.async { [self] in
            let line = text.replacingOccurrences(of: "\n", with: " ")
            guard let handle = openFile() else { return }
            try? handle.write(contentsOf: Data("\(date.formatted(.iso8601)) \(line)\n".utf8))
        }
    }

    /// One old file is kept, so the log never takes more than two times the limit.
    private func openFile() -> FileHandle? {
        let manager = Foundation.FileManager.default
        let url = Self.url
        if let handle {
            let isGone = !manager.fileExists(atPath: url.path)
            if !isGone, ((try? handle.offset()) ?? 0) < Self.sizeLimit { return handle }
            try? handle.close()
            self.handle = nil
            if !isGone {
                let old = url.deletingPathExtension().appendingPathExtension("old.log")
                try? manager.removeItem(at: old)
                try? manager.moveItem(at: url, to: old)
            }
        }
        try? manager.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        if !manager.fileExists(atPath: url.path) {
            manager.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        handle = try? FileHandle(forWritingTo: url)
        _ = try? handle?.seekToEnd()
        return handle
    }
}

import Foundation

/// The name and the id of the app. bismon/window-host/build.sh and check-network.sh read both lines, so change them
/// only here.
enum AppIdentity {
    static let name = "Bismon Window Host"
    static let bundleID = "app.bismon.windowhost"
}

/// Folders of this app. An installed OpenUU uses other folders.
enum AppPaths {
    private static func user(_ directory: Foundation.FileManager.SearchPathDirectory) -> URL {
        Foundation.FileManager.default.urls(for: directory, in: .userDomainMask)[0]
            .appendingPathComponent(AppIdentity.bundleID, isDirectory: true)
    }

    static var support: URL { user(.applicationSupportDirectory) }
    /// identity.json of the Rust core: certificate, device keys and trusted devices.
    static var core: URL { support.appendingPathComponent("core", isDirectory: true) }
    /// Files that a client sends. Emptied at each launch.
    static var cache: URL { user(.cachesDirectory) }
    static var movedWindows: URL { support.appendingPathComponent("moved-windows.json") }

    static func create() {
        let manager = Foundation.FileManager.default
        try? manager.removeItem(at: cache)
        for folder in [support, core, cache, PrivateFileManager.default.temporaryDirectory] {
            try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
            try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        }
    }
}

/// Upstream's `MobileViewportCoordinator` and `InputInjector` write to fixed folders ("Application Support/OpenUU" and
/// "openuu-dragout" in the temporary folder) that an installed OpenUU also uses. A name of this module wins over an
/// imported name, so upstream's unchanged `FileManager.default` means this class, which moves both folders into ours.
typealias FileManager = PrivateFileManager

final class PrivateFileManager: Foundation.FileManager, @unchecked Sendable {
    nonisolated(unsafe) private static let instance = PrivateFileManager()

    override class var `default`: Foundation.FileManager { instance }

    override func urls(
        for directory: Foundation.FileManager.SearchPathDirectory,
        in domainMask: Foundation.FileManager.SearchPathDomainMask
    ) -> [URL] {
        let folders = super.urls(for: directory, in: domainMask)
        guard directory == .applicationSupportDirectory, domainMask == .userDomainMask else { return folders }
        return folders.map { $0.appendingPathComponent(AppIdentity.bundleID, isDirectory: true) }
    }

    override var temporaryDirectory: URL {
        super.temporaryDirectory.appendingPathComponent(AppIdentity.bundleID, isDirectory: true)
    }
}

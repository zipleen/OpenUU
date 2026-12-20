import AppKit

/// No SwiftUI `App`: it needs a scene, and the app has no window of its own.
@main
@MainActor
enum WindowHostApp {
    private static let delegate = AppDelegate() // `NSApplication.delegate` is weak

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.mainMenu = editMenu()
        app.run()
    }

    /// Never visible. Without it, Command-V and the like do nothing in the text fields of the panel.
    private static func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu()
        main.addItem(NSMenuItem()) // the first menu is the one of the app
        let item = NSMenuItem()
        item.submenu = edit
        main.addItem(item)
        return main
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let host = HostController()
    private var statusItem: StatusItem?
    private var signals: [any DispatchSourceSignal] = []
    private var cleanUpTask: Task<Void, Never>?
    private var isCleanedUp = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let copies = NSRunningApplication.runningApplications(withBundleIdentifier: AppIdentity.bundleID)
        if copies.contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
            isCleanedUp = true
            NSApp.terminate(nil)
            return
        }
        for number in [SIGTERM, SIGINT, SIGHUP] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { [weak self] in
                Task { @MainActor [weak self] in self?.quit() }
            }
            source.resume()
            signals.append(source)
        }
        host.activate()
        statusItem = StatusItem(host: host) { [weak self] in self?.quit() }
    }

    /// Cleans up first and terminates after that. `terminate` waits in its own run loop, and called from the main
    /// queue it would block the clean-up for ever.
    func quit() {
        Task {
            await cleanUp()
            NSApp.terminate(nil)
        }
    }

    /// Log out, restart, and quit from another app.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isCleanedUp else { return .terminateNow }
        Task {
            await cleanUp()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    private func cleanUp() async {
        if cleanUpTask == nil {
            // A part that hangs must not keep the app, and its open port, alive.
            DispatchQueue.global().asyncAfter(deadline: .now() + 8) { _exit(0) }
            cleanUpTask = Task { await host.shutDown() }
        }
        await cleanUpTask?.value
        isCleanedUp = true
    }
}

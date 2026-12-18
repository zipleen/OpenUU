import AppKit
import SwiftUI

@main
struct WindowHostApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            PanelView(host: delegate.host) { delegate.quit() }
        } label: {
            MenuBarIcon(host: delegate.host)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarIcon: View {
    @ObservedObject var host: HostController

    var body: some View {
        Image(systemName: host.clientName != nil ? "macwindow.badge.plus" : host.isRunning ? "macwindow" : "macwindow.on.rectangle")
            .accessibilityLabel(AppIdentity.name)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let host = HostController()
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

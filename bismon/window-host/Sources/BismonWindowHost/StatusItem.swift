import AppKit
import Combine
import SwiftUI

/// The menu bar icon and its panel. Not SwiftUI's `MenuBarExtra`: its window keeps the old height when the content gets
/// smaller (a permission is given, a list is cleared), and shows an empty strip above the panel. A popover that follows
/// `preferredContentSize` does the same, so the panel reports its height and we set the size.
@MainActor
final class StatusItem: NSObject, NSPopoverDelegate {
    private let host: HostController
    private let quit: () -> Void
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var changes: AnyCancellable?

    init(host: HostController, quit: @escaping () -> Void) {
        self.host = host
        self.quit = quit
        super.init()
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        popover.contentSize = NSSize(width: PanelView.width, height: 700)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        updateIcon()
        // `objectWillChange` comes before the change: read the new values in the next turn.
        changes = host.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.updateIcon() }
        }
    }

    private func updateIcon() {
        let name = host.clientName != nil ? "macwindow.badge.plus" : host.isRunning ? "macwindow" : "macwindow.on.rectangle"
        item.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: AppIdentity.name)
    }

    @objc private func toggle() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = item.button else { return }
        // New each time, so that the panel starts clean and does no work while it is closed.
        let panel = PanelView(host: host, quit: quit) { [weak self] height in self?.resize(to: height) }
        let controller = NSHostingController(rootView: panel)
        controller.sizingOptions = []
        popover.contentViewController = controller
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        let window = popover.contentViewController?.view.window
        window?.makeKey() // for the text fields
        window?.makeFirstResponder(nil) // but a key typed now must not change the port
    }

    private func resize(to height: CGFloat) {
        let most = (item.button?.window?.screen?.visibleFrame.height ?? 900) - 40
        popover.contentSize = NSSize(width: PanelView.width, height: min(height, most))
    }

    func popoverDidClose(_ notification: Notification) {
        if !popover.isShown { popover.contentViewController = nil }
    }
}

import AppKit
import SwiftUI

/// Asks "Allow this device?" in a small window above all others. It does not take the keyboard, so a key that the user
/// types at that moment can not answer it.
@MainActor
final class ApprovalWindow {
    private var panel: NSPanel?

    func show(_ device: WaitingDevice, decide: @escaping (Bool) -> Void) {
        close()
        let view = NSHostingController(rootView: ApprovalView(device: device, decide: decide).padding(20).frame(width: 360))
        view.sizingOptions = .preferredContentSize
        let panel = NSPanel(contentViewController: view)
        panel.styleMask = [.titled, .nonactivatingPanel]
        panel.title = AppIdentity.name
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.center()
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func close() {
        panel?.orderOut(nil)
        panel = nil
    }
}

/// The question, also shown in the menu bar panel.
struct ApprovalView: View {
    let device: WaitingDevice
    let decide: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(UIText.allowQuestion(device.name)).font(.headline).fixedSize(horizontal: false, vertical: true)
            Text(device.ip).monospacedDigit().textSelection(.enabled)
            Text(UIText.allowHint).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(UIText.deny) { decide(false) }
                Button(UIText.allow) { decide(true) }
            }
        }
    }
}

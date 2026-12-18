import SwiftUI

/// The panel under the menu bar icon.
struct PanelView: View {
    @ObservedObject var host: HostController
    let quit: () -> Void

    @State private var showsPassword = false
    @State private var portDraft = HostController.defaultPort

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            sharing
            if !host.hasAllPermissions {
                Divider()
                permissions
            }
            Divider()
            connection
            Divider()
            devices
            Divider()
            options
            Divider()
            Button(UIText.quit, action: quit)
        }
        .padding(16)
        .frame(width: 340)
        .onAppear {
            portDraft = host.port
            showsPassword = false
            host.refresh()
        }
    }

    private var sharing: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(get: { host.wantsRunning }, set: { host.setSharing($0) })) {
                Text(UIText.sharing).font(.headline).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .disabled(host.isBusy)
            HStack {
                Text(status).foregroundStyle(.secondary)
                Spacer()
                if host.clientName != nil {
                    Button(UIText.disconnect) { host.disconnectClient() }
                }
            }
            if let notice = host.notice {
                hint(notice).foregroundStyle(.orange)
            }
        }
    }

    private var status: String {
        if host.isBusy { return UIText.working }
        if let name = host.clientName { return UIText.connected(name) }
        return host.isRunning ? UIText.waiting : UIText.off
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(UIText.permissions).font(.headline)
            permission(UIText.screenRecording, UIText.screenRecordingHint, isOn: host.hasScreenPermission) {
                host.openScreenRecordingSettings()
            }
            permission(UIText.accessibility, UIText.accessibilityHint, isOn: host.hasAccessibilityPermission) {
                host.openAccessibilitySettings()
            }
            hint(UIText.permissionHint)
            Button(UIText.checkAgain) { Task { await host.checkPermissions() } }
        }
    }

    private func permission(_ title: String, _ text: String, isOn: Bool, open: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: isOn ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundStyle(isOn ? Color.green : Color.orange)
            VStack(alignment: .leading) {
                Text(title)
                hint(text)
            }
            Spacer()
            if !isOn { Button(UIText.openSettings, action: open) }
        }
    }

    private var connection: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent(UIText.address) {
                Text(host.addresses.isEmpty ? UIText.noAddress : host.addresses.joined(separator: "\n"))
                    .monospacedDigit()
                    .textSelection(.enabled)
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent(UIText.port) {
                TextField(UIText.port, value: $portDraft, format: .number.grouping(.never))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 70)
                    .disabled(host.isBusy)
                    .onSubmit {
                        host.setPort(portDraft)
                        portDraft = host.port
                    }
            }
            if portDraft != host.port { hint(UIText.portHint) }
            LabeledContent(UIText.password) {
                Text(showsPassword ? host.password : "••••••••").monospaced()
            }
            HStack {
                Button(showsPassword ? UIText.hide : UIText.show) { showsPassword.toggle() }
                Spacer()
                Button(UIText.newPassword) { host.changePassword() }.disabled(host.isBusy)
            }
            hint(UIText.newPasswordHint)
        }
    }

    private var devices: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(UIText.trustedDevices).font(.headline)
            if host.trustedPeers.isEmpty { hint(UIText.noTrustedDevices) }
            ForEach(host.trustedPeers) { peer in
                HStack {
                    Text(peer.device_name).lineLimit(1)
                    Spacer()
                    Button(UIText.remove) { host.removeTrustedPeer(peer) }
                }
            }
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(UIText.options).font(.headline)
            Toggle(UIText.hideWindows, isOn: $host.hideWindows)
            hint(UIText.hideWindowsHint)
            Toggle(UIText.shareClipboard, isOn: $host.shareClipboard)
            Toggle(UIText.shareSound, isOn: $host.sendSound)
            Toggle(UIText.muteMac, isOn: $host.muteMac).disabled(!host.sendSound)
            Toggle(UIText.sendNotifications, isOn: $host.sendNotifications)
            Toggle(UIText.openAtLogin, isOn: Binding(get: { host.opensAtLogin }, set: { host.setOpensAtLogin($0) }))
            if host.loginNeedsApproval { hint(UIText.approveLogin) }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

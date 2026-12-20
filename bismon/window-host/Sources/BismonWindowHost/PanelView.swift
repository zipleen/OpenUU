import NetworkRules
import SwiftUI

/// The panel under the menu bar icon.
struct PanelView: View {
    @ObservedObject var host: HostController
    let quit: () -> Void

    @State private var showsPassword = false
    @State private var portDraft = HostController.defaultPort
    @State private var contentHeight: CGFloat = 600
    @State private var networksDraft: String?
    @State private var networksProblem: String?

    var body: some View {
        // The window of a menu bar item takes the size of its content, and a scroll view alone has no height. So it gets
        // the height of the content, or of the display if that is smaller.
        ScrollView {
            content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 340, height: min(contentHeight, (NSScreen.main?.visibleFrame.height ?? 900) - 20))
        .onAppear {
            portDraft = host.port
            showsPassword = false
            networksDraft = nil
            networksProblem = nil
            host.refresh()
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            sharing
            if let device = host.waitingDevice {
                Divider()
                ApprovalView(device: device) { host.decide(device, allow: $0) }
            }
            if !host.hasAllPermissions {
                Divider()
                permissions
            }
            Divider()
            connection
            Divider()
            devices
            Divider()
            logins
            Divider()
            networks
            Divider()
            options
            Divider()
            Button(UIText.quit, action: quit)
        }
        .padding(16)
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
            Toggle(UIText.askForNewDevices, isOn: $host.asksForNewDevices)
            hint(UIText.askForNewDevicesHint)
        }
    }

    private var logins: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(UIText.recentLogins).font(.headline)
                Spacer()
                if !host.logins.attempts.isEmpty { Button(UIText.clear) { host.clearLogins() } }
                Button(UIText.openLog) { host.openLog() }
            }
            if host.logins.attempts.isEmpty { hint(UIText.noRecentLogins) }
            ForEach(host.logins.attempts.prefix(5)) { login in
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(login.ip).monospacedDigit().textSelection(.enabled)
                        Text(login.name).foregroundStyle(.secondary)
                        Spacer()
                        Text(login.date, format: .dateTime.day().month().hour().minute()).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    hint(UIText.login(login.result) + (login.count > 1 ? " (\(login.count)×)" : ""))
                }
            }
        }
    }

    private var networks: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(UIText.allowedNetworks).font(.headline)
                Spacer()
                if networksDraft == nil {
                    Button(UIText.edit) { networksDraft = host.networks.entries.joined(separator: "\n") }
                }
            }
            if let draft = networksDraft {
                TextEditor(text: Binding(get: { draft }, set: { networksDraft = $0 }))
                    .font(.body.monospaced())
                    .frame(height: 120)
                if let networksProblem { hint(networksProblem).foregroundStyle(.orange) }
                hint(UIText.allowedNetworksHint)
                HStack {
                    Button(UIText.reset) { networksDraft = NetworkList.standard.entries.joined(separator: "\n") }
                    Spacer()
                    Button(UIText.cancel) { networksDraft = nil; networksProblem = nil }
                    Button(UIText.save) {
                        networksProblem = host.setNetworks(draft)
                        if networksProblem == nil { networksDraft = nil }
                    }
                }
            } else {
                hint(host.networks.entries.joined(separator: ", "))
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

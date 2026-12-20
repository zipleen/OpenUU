import AppKit
import Combine
import COpenUUCore
import CoreGraphics
import Foundation
import NetworkRules

/// The host: the only part of upstream's `App/OpenUUApp.swift` (class `AppState`) that a server needs. The order of
/// the steps follows upstream, so that stock OpenUU clients work. When the pin moves, compare with `setupHostCallbacks`,
/// `configureCaptureManager`, `setupSharedManagers`, `stopHostService` and `stopAllHostStreams` there.
@MainActor
final class HostController: ObservableObject {
    private enum Key {
        static let isOn = "sharingOn"
        static let port = "port"
        static let hideWindows = "hideWindows"
        static let clipboard = "shareClipboard"
        static let sound = "sendSound"
        static let muteMac = "muteMac"
        static let notifications = "sendNotifications"
        static let networks = "allowedNetworks"
        static let asksForNewDevices = "askForNewDevices"
    }

    nonisolated static let defaultPort = 39481
    private static let captureFPS = 45

    // MARK: State for the panel

    @Published private(set) var isRunning = false
    @Published private(set) var isBusy = false
    @Published private(set) var wantsRunning = UserDefaults.standard.bool(forKey: Key.isOn)
    @Published private(set) var clientName: String?
    @Published private(set) var notice: String?
    @Published private(set) var password = ""
    @Published private(set) var addresses: [String] = []
    @Published private(set) var trustedPeers: [TrustedPeerModel] = []
    @Published private(set) var hasScreenPermission = false
    @Published private(set) var hasAccessibilityPermission = false
    @Published private(set) var opensAtLogin = false
    @Published private(set) var loginNeedsApproval = false
    @Published private(set) var port: Int
    @Published private(set) var networks: NetworkList
    @Published private(set) var waitingDevice: WaitingDevice?
    @Published private(set) var logins = LoginHistory()

    @Published var asksForNewDevices: Bool {
        didSet { store(asksForNewDevices, Key.asksForNewDevices); loginGuard.setAsksForNewDevices(asksForNewDevices) }
    }
    @Published var hideWindows: Bool { didSet { store(hideWindows, Key.hideWindows); applyWindowHiding() } }
    @Published var shareClipboard: Bool {
        didSet { store(shareClipboard, Key.clipboard); clipboard.isEnabled = shareClipboard }
    }
    @Published var sendSound: Bool { didSet { store(sendSound, Key.sound); applyAudioPreferences() } }
    @Published var muteMac: Bool {
        didSet {
            store(muteMac, Key.muteMac)
            clientMuteHost = nil
            applyAudioPreferences()
        }
    }
    @Published var sendNotifications: Bool {
        didSet { store(sendNotifications, Key.notifications); notifications.setEnabled(sendNotifications) }
    }

    var hasAllPermissions: Bool { hasScreenPermission && hasAccessibilityPermission }

    // MARK: Parts

    private let bridge: OpenUUBridge
    private let generation = HostCaptureGeneration()
    private let gate = PeerGate()
    private let loginGuard: LoginGuard
    private let approvalWindow = ApprovalWindow()
    private let input = InputInjector()
    private let sleep = SleepPreventer()
    private let virtualDisplay = VirtualDisplayManager()
    private let catalog = HostAppLibraryCatalog()
    private let clipboard = ClipboardSyncManager()
    private let notifications = NotificationBadgeMonitor()
    private let ledger = WindowLedger()
    private var capture = MultiWindowCaptureManager()
    /// Made in `activate`: its init already puts windows back after a crash.
    private lazy var viewport = MobileViewportCoordinator(virtualDisplayManager: virtualDisplay)

    // MARK: Session

    private var hasOpenSession = false
    private var streamCount = 0 { didSet { sendDiagnosticState() } }
    private var clientAudioEnabled = true
    private var clientMuteHost: Bool?
    private var appListRequestedSession: UInt64?
    private var clientAddress: IPAddress?
    private var receivedFiles: [UInt32: [URL]] = [:]
    private var receivedFileTasks: [UInt32: Task<Void, Never>] = [:]
    private var ledgerTask: Task<Void, Never>?
    private var timer: Timer?

    init() {
        let settings = UserDefaults.standard
        settings.register(defaults: [
            Key.port: Self.defaultPort, Key.hideWindows: false, Key.clipboard: true,
            Key.sound: true, Key.muteMac: true, Key.notifications: false, Key.asksForNewDevices: true,
        ])
        // A saved list that can not be read is replaced by the standard one, which still has internal networks only.
        let networks = settings.string(forKey: Key.networks).flatMap { try? NetworkList(parsing: $0) } ?? .standard
        let asksForNewDevices = settings.bool(forKey: Key.asksForNewDevices)
        self.networks = networks
        self.asksForNewDevices = asksForNewDevices
        loginGuard = LoginGuard(networks: networks, asksForNewDevices: asksForNewDevices)
        port = settings.integer(forKey: Key.port)
        hideWindows = settings.bool(forKey: Key.hideWindows)
        shareClipboard = settings.bool(forKey: Key.clipboard)
        sendSound = settings.bool(forKey: Key.sound)
        muteMac = settings.bool(forKey: Key.muteMac)
        sendNotifications = settings.bool(forKey: Key.notifications)

        // All of this must come before the core starts.
        umask(0o077) // files that a client sends
        AppPaths.create()
        _ = AppPaths.core.path.withCString { core in
            AppPaths.cache.path.withCString { cache in openuu_set_app_dirs(core, cache) }
        }
        // At each login the core tries seven ports of proxy programs on this Mac, to describe the network to the client.
        // It skips that when this variable has any value. Nothing else in this process reads it.
        setenv("HTTPS_PROXY", "none", 1)
        // The private keys go to the Keychain only. Without the store the core would write them to a file: stop.
        guard IdentityStore.install() else { fatalError("The identity store of the core could not be set.") }
        bridge = OpenUUBridge()
    }

    /// Call it once, after the check that no other copy of the app runs.
    func activate() {
        connectCallbacks()
        connectParts()
        observeScreens()
        loadPassword()
        refresh()
        ledger.recoverAfterCrash()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
        if wantsRunning { start() }
    }

    private func store(_ value: Bool, _ key: String) { UserDefaults.standard.set(value, forKey: key) }

    private func tick() {
        refreshPermissions()
        ledger.recoverAfterCrash()
        if isRunning { refreshTrustedPeers() }
        // Sharing is on but a permission was missing: start as soon as it is there.
        if wantsRunning, !isRunning, !isBusy, hasAllPermissions, notice == UIText.needPermissions { start() }
    }

    /// For the panel, each time it opens.
    func refresh() {
        refreshPermissions()
        refreshTrustedPeers()
        addresses = LocalNetwork.addresses()
        opensAtLogin = LoginItem.isOn
        loginNeedsApproval = LoginItem.needsApproval
    }

    // MARK: On and off

    func setSharing(_ on: Bool) {
        wantsRunning = on
        store(on, Key.isOn)
        notice = nil
        if on {
            start()
        } else {
            Task { await stop() }
        }
    }

    private func start() {
        guard wantsRunning, !isRunning, !isBusy else { return }
        refreshPermissions()
        guard hasAllPermissions else {
            notice = UIText.needPermissions
            return
        }
        guard password.count == 8 else {
            notice = UIText.keychainFailed
            return
        }
        isBusy = true
        notice = nil
        Task {
            // The network stack frees the port of a host that just stopped a moment later.
            var isStarted = false
            for attempt in 0..<8 {
                if attempt > 0 { try? await Task.sleep(for: .milliseconds(300)) }
                if bridge.startHost(port: UInt16(clamping: port), preferredPIN: password) != nil {
                    isStarted = true
                    break
                }
            }
            isBusy = false
            guard isStarted else {
                notice = UIText.notStarted
                return
            }
            isRunning = true
            updatePower()
            sendDiagnosticState()
            refresh()
            OpenUULogger.shared.info("HOST", "started port=\(port)")
            if !wantsRunning { await stop() } // switched off in the meantime
        }
    }

    /// Ends sharing and puts every window back. Returns when that is done.
    func stop() async {
        guard isRunning, !isBusy else { return }
        isBusy = true
        loginGuard.denyWaitingDevice()
        generation.advance()
        hasOpenSession = false
        clientName = nil
        clientAddress = nil
        notifications.stop()
        clipboard.stop()
        cancelReceivedFiles()
        await viewport.restoreAll(destroyMobileVirtualDisplay: true)
        await capture.stopAll()
        streamCount = 0
        sleep.releaseAll()
        bridge.stopHost()
        input.setMobileViewportTarget(onlyMobileWindow: false, targetWindowID: 0)
        input.setVirtualDisplayID(0)
        capture.useVirtualDisplayMode = false
        if virtualDisplay.isActive { virtualDisplay.destroyVirtualDisplay() }
        await ledgerTask?.value
        isRunning = false
        isBusy = false
        OpenUULogger.shared.info("HOST", "stopped")
        // Switched on again while it stopped.
        if wantsRunning, !isQuitting { start() }
    }

    private var isQuitting = false

    /// Quit, log out and SIGTERM.
    func shutDown() async {
        isQuitting = true
        timer?.invalidate()
        while isBusy { try? await Task.sleep(for: .milliseconds(50)) }
        await stop()
        capture.audioStreamer.stopSynchronously()
        sleep.releaseAll()
    }

    func setPort(_ value: Int) {
        guard (1024...65535).contains(value), value != port, !isBusy else { return }
        port = value
        UserDefaults.standard.set(value, forKey: Key.port)
        restart()
    }

    private func restart() {
        guard isRunning else {
            if wantsRunning { start() }
            return
        }
        Task { await stop() } // `stop` starts again because `wantsRunning` is still on
    }

    // MARK: Password

    private func loadPassword() {
        switch PasswordStore.load() {
        case .found(let saved): password = saved
        case .missing: changePassword()
        case .failed: notice = UIText.keychainFailed
        }
    }

    func changePassword() {
        guard !isBusy else { return }
        let new = bridge.generateAccessCode(strongAlphanumeric: true)
        guard new.count == 8, PasswordStore.save(new) else {
            notice = UIText.keychainFailed
            return
        }
        password = new
        notice = nil
        restart()
    }

    // MARK: Devices

    func disconnectClient() {
        guard hasOpenSession || clientName != nil else { return }
        // The core sends no "client disconnected" for a disconnect from this side.
        generation.advance()
        bridge.disconnect()
        endSession()
    }

    func removeTrustedPeer(_ peer: TrustedPeerModel) {
        let isConnected = clientName != nil && bridge.getIdentitySnapshot()?.active_peer_id == peer.device_id
        _ = bridge.removeTrustedPeer(deviceID: peer.device_id)
        if isConnected { disconnectClient() }
        refreshTrustedPeers()
    }

    private func refreshTrustedPeers() {
        guard let peers = bridge.getIdentitySnapshot()?.trusted_peers, peers != trustedPeers else { return }
        trustedPeers = peers
    }

    func decide(_ device: WaitingDevice, allow: Bool) { loginGuard.decide(device, allow: allow) }

    /// Returns the text of the problem, or nil if the list is saved.
    func setNetworks(_ text: String) -> String? {
        do {
            let list = try NetworkList(parsing: text)
            networks = list
            UserDefaults.standard.set(list.entries.joined(separator: "\n"), forKey: Key.networks)
            loginGuard.setNetworks(list)
            OpenUULogger.shared.info("HOST", "allowed networks: \(list.entries.joined(separator: ", "))")
            if let clientAddress, !list.contains(clientAddress) { disconnectClient() }
            return nil
        } catch NetworkList.Problem.notANetwork(let word) {
            return UIText.notANetwork(word)
        } catch NetworkList.Problem.notInternal(let word) {
            return UIText.notInternal(word)
        } catch {
            return UIText.noNetworks
        }
    }

    func clearLogins() { logins.clear() }

    func openLog() {
        LogFile.shared.write("[HOST] log opened") // makes the file if there is none
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            NSWorkspace.shared.open(LogFile.url)
        }
    }

    private func received(_ report: LoginGuard.Report) {
        switch report {
        case .waiting(let device):
            waitingDevice = device
            OpenUULogger.shared.info("HOST", "login ip=\(device.ip) name=\(device.name) result=waiting for an answer")
            approvalWindow.show(device) { [weak self] allow in self?.decide(device, allow: allow) }
        case .waitingEnded:
            waitingDevice = nil
            approvalWindow.close()
        case .result(let result, let ip, let name):
            // Only the first of many equal attempts goes to the log.
            guard logins.add(result, ip: ip, name: name) else { return }
            let line = "login ip=\(ip) name=\(name) result=\(UIText.login(result))"
            switch result {
            case .connected, .approved: OpenUULogger.shared.info("HOST", line)
            default: OpenUULogger.shared.warn("HOST", line)
            }
        }
    }

    // MARK: Permissions and login item

    private func refreshPermissions() {
        let accessibility = InputInjector.hasAccessibilityPermission(prompt: false)
        let screen = CGPreflightScreenCaptureAccess() || hasDirectCapture
        if accessibility != hasAccessibilityPermission { hasAccessibilityPermission = accessibility }
        if screen != hasScreenPermission { hasScreenPermission = screen }
    }

    private var hasDirectCapture = false

    /// macOS can say "no" until the app opens again, also when the capture already works. Try a real one.
    func checkPermissions() async {
        hasDirectCapture = (try? await WindowCatalog.fetchWindows()) != nil
        refreshPermissions()
    }

    func openScreenRecordingSettings() {
        _ = CGRequestScreenCaptureAccess()
        openPrivacySettings("Privacy_ScreenCapture")
    }

    func openAccessibilitySettings() {
        _ = InputInjector.hasAccessibilityPermission(prompt: true)
        openPrivacySettings("Privacy_Accessibility")
    }

    private func openPrivacySettings(_ page: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)") else { return }
        NSWorkspace.shared.open(url)
    }

    func setOpensAtLogin(_ on: Bool) {
        if !LoginItem.set(on) { notice = UIText.loginItemFailed }
        opensAtLogin = LoginItem.isOn
        loginNeedsApproval = LoginItem.needsApproval
    }

    // MARK: Events of the core

    /// Runs `body` on the main thread, in order, and only if `session` is still the current one.
    private nonisolated func onMain(_ session: UInt64, _ body: @escaping @MainActor @Sendable (HostController) -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard self.generation.current == session else { return }
                body(self)
            }
        }
    }

    /// Both closures run on a thread of the core.
    private func connectCallbacks() {
        let generation = self.generation
        let gate = self.gate
        let input = self.input
        let loginGuard = self.loginGuard

        loginGuard.install { [weak self] report in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.received(report) } }
        }

        bridge.onStatus = { @Sendable [weak self] message in
            guard let self else { return }
            // Never log `message`: "host listening on port" has the password in it.
            if message.hasPrefix("client connected:") {
                let name = message.dropFirst("client connected:".count)
                    .replacingOccurrences(of: " (LAN/IP)", with: "")
                    .trimmingCharacters(in: .whitespaces)
                let session = generation.advance()
                self.onMain(session) { $0.clientConnected(name, session: session) }
            } else if message == "client disconnected" {
                let session = generation.advance()
                self.onMain(session) { $0.endSession() }
            } else if message.hasPrefix("accept error:") {
                // The two texts of the core: UNIFIED_AUTH_OR_CODE_ERR and RATE_LIMIT_ERR in wan.rs.
                let text = message.contains("访问密码错误") ? UIText.wrongPassword
                    : message.contains("尝试次数过多") ? UIText.tooManyTries : nil
                if let text { self.onMain(generation.current) { $0.notice = text } }
            }
        }

        bridge.onControlEvent = { @Sendable [weak self] event in
            guard let self else { return }
            let session = generation.current
            if event.type == "link_quality" {
                // The core sends this first, before any message of the client, and again when the address changes: a
                // phone can move to another network in a session. `LoginGuard` checked the address of the login.
                // `physical_lan` is not the question here: it is false for another subnet, a VLAN, and WireGuard.
                let address = IPAddress(socketAddress: event.remote_addr ?? "")
                let isLocal = address.map(loginGuard.allows) ?? false
                let tier = StreamNetworkTier(rawValue: event.link_mode ?? "") ?? .lan
                let wasOpen = gate.isOpen(session)
                gate.set(session, open: isLocal)
                let roundTrip = event.rtt_ms ?? 0
                self.onMain(session) { host in
                    guard isLocal else { return host.refuseClient(at: address) }
                    host.clientAddress = address
                    host.capture.setLink(tier, rttMs: roundTrip)
                    if !wasOpen { host.beginSession(session) }
                }
                return
            }
            guard gate.isOpen(session) else { return }
            if !self.handle(event, session: session) { input.handleControlEvent(event) }
        }
    }

    /// Returns false for an event that is mouse, keyboard or another kind of input.
    private nonisolated func handle(_ event: ControlEventMessage, session: UInt64) -> Bool {
        switch event.type {
        case "relay_budget":
            break // only for a relay, which this build does not have
        case "stream_quality":
            let noHEVC = event.hevc_unsupported ?? false
            let quality = ClientStreamQualityConfig(
                mode: StreamQualityMode(rawValue: event.quality_mode ?? 0) ?? .auto,
                maxLongEdge: Int(event.max_long_edge ?? 0),
                maxFPS: Int(event.max_fps ?? 0),
                maxBitrateKbps: Int(event.max_bitrate_kbps ?? 0),
                preferHEVC: (event.prefer_hevc ?? false) && !noHEVC,
                hevcUnsupported: noHEVC
            )
            onMain(session) { $0.capture.clientQuality = quality }
        case "congestion_hint":
            onMain(session) { $0.capture.handleCongestion(windowID: event.window_id ?? 0) }
        case "list_apps_req":
            let includeInstalled = event.include_installed ?? false
            onMain(session) { host in
                if !includeInstalled { host.appListRequestedSession = session }
                Task { await host.sendAppList(session: session, includeInstalled: includeInstalled) }
            }
        case "mobile_viewport":
            onMain(session) { host in Task { await host.handleViewport(event, session: session) } }
        case "app_action":
            onMain(session) { host in Task { await host.handleAppAction(event, session: session) } }
        case "start_session":
            onMain(session) { $0.startSharing(bundleID: event.bundle_id ?? "", windowID: event.window_id ?? 0, session: session) }
        case "stop_session":
            guard let windowID = event.window_id else { break }
            onMain(session) { host in Task { await host.capture.stopWindow(windowID: windowID) } }
        case "request_keyframe":
            onMain(session) { host in
                Task { await host.sendKeyframe(windowID: event.window_id ?? 0, session: session) }
            }
        case "audio_control":
            onMain(session) { host in
                host.clientAudioEnabled = event.audio_enabled ?? true
                host.clientMuteHost = event.mute_host
                host.applyAudioPreferences()
            }
        case "clipboard_sync":
            onMain(session) { host in
                host.clipboard.applyRemoteClipboard(
                    hash: event.content_hash ?? "", clipKind: event.clip_kind ?? 0, text: event.text,
                    mimeType: event.mime_type, imageBase64: event.image_b64
                )
            }
        case "file_drop":
            guard let path = event.local_path, !path.isEmpty, let windowID = event.window_id else { break }
            onMain(session) { $0.receiveFile(URL(fileURLWithPath: path), windowID: windowID) }
        default:
            return false
        }
        return true
    }

    // MARK: Session life

    /// `LoginGuard` let the client in. It gets nothing until `link_quality` gives an allowed address.
    private func clientConnected(_ name: String, session: UInt64) {
        // A client can come back before its old connection times out. Keep the capture targets, but start no stream.
        capture = MultiWindowCaptureManager(replacing: capture)
        configureCapture(session: session)
        streamCount = 0
        hasOpenSession = false
        clientName = name
        cancelReceivedFiles()
    }

    private func beginSession(_ session: UInt64) {
        hasOpenSession = true
        notice = nil
        sleep.wakeDisplay(force: true)
        updatePower()
        applyWindowHiding()
        viewport.cancelDisconnectGrace()
        clientAudioEnabled = true
        clientMuteHost = nil
        applyAudioPreferences()
        refreshTrustedPeers()
        clipboard.start()
        notifications.start()
        OpenUULogger.shared.info("HOST", "session open")
        Task {
            _ = await sleep.ensureDisplayAwake()
            guard generation.current == session else { return }
            await sendAppList(session: session, isGreeting: true)
        }
    }

    /// The client moved to a network that is not allowed.
    private func refuseClient(at address: IPAddress?) {
        received(.result(.otherNetwork, ip: address?.text ?? "", name: LoginGuard.clean(clientName ?? "")))
        disconnectClient()
        notice = UIText.notLocal
    }

    private func endSession() {
        OpenUULogger.shared.info("HOST", "session ended")
        hasOpenSession = false
        clientName = nil
        clientAddress = nil
        updatePower()
        applyWindowHiding()
        clientAudioEnabled = true
        clientMuteHost = nil
        notifications.stop()
        clipboard.stop()
        capture.retire()
        streamCount = 0
        guard viewport.activeSpec?.enabled == true else {
            input.setMobileViewportTarget(onlyMobileWindow: false, targetWindowID: 0)
            return
        }
        // A phone that changes network comes back within seconds: keep its window size that long.
        viewport.scheduleDisconnectGraceRestore(seconds: viewport.configuredDisconnectGraceSeconds) { [weak self] in
            self?.input.setMobileViewportTarget(onlyMobileWindow: false, targetWindowID: 0)
        }
    }

    // MARK: Capture

    private func configureCapture(session: UInt64) {
        let generation = self.generation
        let bridge = self.bridge
        let sleep = self.sleep
        // Encoder threads.
        capture.onEncodedFrame = { @Sendable codec, flags, windowID, time, width, height, data in
            generation.sendIfCurrent(session) {
                bridge.sendVideoFrame(
                    codec: codec, flags: flags, windowID: windowID, timestampUS: time,
                    width: width, height: height, data: data
                )
            }
        }
        capture.onEncodedAudio = { @Sendable codec, flags, channels, sampleRate, time, data in
            generation.sendIfCurrent(session) {
                bridge.sendAudioFrame(
                    codec: codec, flags: flags, channels: channels, sampleRate: sampleRate,
                    timestampUS: time, data: data
                )
            }
        }
        capture.onTopologyChanged = { [weak self] windows in
            guard let self, generation.current == session else { return }
            self.streamCount = windows.count
            bridge.sendWindowTopology(windows, generation: generation, session: session)
            guard let first = windows.first(where: { $0.kind == 0 }),
                  let spec = self.viewport.activeSpec, spec.enabled, spec.targetWindowID == 0 else { return }
            Task { [weak self] in
                guard generation.current == session else { return }
                await self?.viewport.fitNewlyAdoptedWindowIfNeeded(windowID: first.window_id)
                guard generation.current == session else { return }
                await self?.capture.syncNow()
            }
        }
        capture.onWindowContentInset = { [weak self] windowID, inset in
            guard generation.current == session else { return }
            self?.input.setContentInset(for: windowID, inset: inset)
        }
        capture.virtualDisplayManager = virtualDisplay
        capture.useVirtualDisplayMode = false
        capture.dynamicResolutionEnabled = true
        capture.targetFPS = Self.captureFPS
        capture.ensureDisplayAwakeForCapture = { await sleep.ensureDisplayAwake() }
        capture.isDisplayEffectivelyAsleep = { sleep.isDisplayEffectivelyAsleep() }
    }

    private func connectParts() {
        let bridge = self.bridge
        let sleep = self.sleep
        configureCapture(session: generation.current)
        applyAudioPreferences()

        viewport.onWindowFitted = { [weak self] windowID in
            self?.capture.notifyWindowResized(windowID: windowID)
            self?.capture.requestKeyframe(windowID: windowID)
        }
        virtualDisplay.onDisplayIDChanged = { [weak self] displayID in
            self?.virtualDisplayChanged(displayID)
        }

        clipboard.isEnabled = shareClipboard
        clipboard.onSendText = { [weak self] hash, text in
            guard self?.hasOpenSession == true else { return }
            bridge.sendClipboardText(hash: hash, text: text)
        }
        clipboard.onSendImage = { [weak self] hash, type, data in
            guard self?.hasOpenSession == true else { return }
            bridge.sendClipboardImage(hash: hash, mimeType: type, data: data)
        }
        clipboard.onSendFiles = { [weak self] files in
            guard self?.hasOpenSession == true else { return }
            for file in files { bridge.sendFileBlob(windowID: 0, x: 0, y: 0, fileURL: file) }
        }

        // The closures below run on the queues of these parts.
        notifications.setEnabled(sendNotifications)
        notifications.onNotification = { @Sendable bundleID, title, subtitle, body in
            bridge.sendNotification(bundleID: bundleID, title: title, subtitle: subtitle, body: body)
        }
        notifications.onBadgeChanged = { @Sendable bundleID, badge in
            bridge.sendBadgeUpdate(bundleID: bundleID, badgeText: badge)
        }

        // `input.onDebugLog` stays empty: upstream puts the typed text in it.
        input.silentMode = true
        input.hoverCursorSync = true
        input.onUserInputActivity = { @Sendable in sleep.wakeDisplay(force: false) }
        input.onCursorKindChanged = { @Sendable kind in bridge.sendCursorUpdate(kind: kind) }
        input.onBeforeCloseWindow = { @Sendable [weak self] windowID in
            guard let self else { return }
            Task { @MainActor in self.viewport.restoreBeforeClosing(windowID: windowID) }
        }
        input.onWindowResized = { @Sendable [weak self] windowID in
            guard let self else { return }
            Task { @MainActor in self.capture.notifyWindowResized(windowID: windowID) }
        }
        input.onNormalWindowInteracted = { @Sendable [weak self] windowID in
            guard let self else { return }
            Task { @MainActor in self.capture.notifyNormalWindowInteracted(windowID: windowID) }
        }
        input.onWindowLeftClickReleased = { @Sendable [weak self] windowID, x, y, size in
            guard let self else { return }
            Task { @MainActor in
                self.capture.notifyWindowLeftClickReleased(windowID: windowID, relX: x, relY: y, winSize: size)
            }
        }
        input.onDragOutFilesDetected = { @Sendable [weak self] files in
            guard let self else { return }
            Task { @MainActor in
                guard self.hasOpenSession else { return }
                for file in files { bridge.sendFileBlob(windowID: 0xFFFF_FFFE, x: 0, y: 0, fileURL: file) }
            }
        }
    }

    private func observeScreens() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.capture.handleDisplayDidSleep() }
        }
        center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updatePower()
                if self.hasOpenSession { await self.capture.handleDisplayDidWake() }
            }
        }
    }

    private func updatePower() {
        sleep.updateState(
            hostListening: isRunning,
            activeClientConnected: isRunning && hasOpenSession,
            preventDisplaySleepDuringSession: true
        )
    }

    private func applyAudioPreferences() {
        capture.setAudioPreferences(enabled: sendSound && clientAudioEnabled, muteHost: clientMuteHost ?? muteMac)
    }

    /// The numbers that a stock client shows in its connection report.
    private func sendDiagnosticState() {
        bridge.updateHostDiagState(
            activeStreams: UInt32(max(0, streamCount)),
            targetFPS: UInt32(Self.captureFPS),
            dynamicResEnabled: true,
            hasScreenPermission: hasScreenPermission,
            hasInputPermission: hasAccessibilityPermission
        )
    }

    // MARK: Requests of the client

    private func startSharing(bundleID: String, windowID: UInt32, session: UInt64) {
        capture.discardResumeTargets()
        capture.isRelocationPaused = false
        if shouldHideWindows {
            ledger.record()
            input.setVirtualDisplayID(virtualDisplay.displayID)
        }
        Task {
            guard generation.current == session else { return }
            if windowID != 0 {
                await capture.focusAndShareSpecificWindow(bundleID: bundleID, windowID: windowID)
            } else {
                await capture.addSharedApp(bundleID: bundleID)
            }
        }
    }

    private func sendKeyframe(windowID: UInt32, session: UInt64) async {
        guard generation.current == session else { return }
        if SleepPreventer.isMainDisplayAsleep() {
            _ = await sleep.ensureDisplayAwake()
            guard generation.current == session else { return }
            await capture.handleDisplayDidWake()
            guard generation.current == session else { return }
        }
        await capture.requestClientKeyframe(windowID: windowID)
    }

    private func sendAppList(session: UInt64, includeInstalled: Bool = false, isGreeting: Bool = false) async {
        // The list that nobody asked for is small, and not sent when the client already asked for one.
        func isWanted() -> Bool {
            generation.current == session && (!isGreeting || appListRequestedSession != session)
        }
        guard isWanted() else { return }
        let apps = await catalog.buildAppList(
            includeInstalled: includeInstalled,
            compactIcons: isGreeting,
            zoomCoordinator: viewport,
            virtualDisplayID: virtualDisplay.displayID
        )
        guard isWanted() else { return }
        notifications.updateWatchedApps(
            apps.filter { !$0.is_installed_only && $0.bundle_id != MultiWindowCaptureManager.fullDesktopBundleID }
                .map { (bundleID: $0.bundle_id, name: $0.name) }
        )
        bridge.sendAppList(apps)
    }

    private func handleAppAction(_ event: ControlEventMessage, session: UInt64) async {
        guard generation.current == session else { return }
        await catalog.handleAppAction(
            action: event.action ?? 0,
            bundleID: event.bundle_id ?? "",
            pid: event.pid ?? 0,
            windowID: event.window_id ?? 0,
            captureManager: capture,
            zoomCoordinator: viewport
        )
        await sendAppList(session: session)
    }

    private func handleViewport(_ event: ControlEventMessage, session: UInt64) async {
        guard generation.current == session else { return }
        let isEnabled = event.enabled ?? false
        let target = event.target_window_id ?? 0
        let zoom = event.font_zoom_delta ?? 0
        await viewport.handleViewportRequest(
            enabled: isEnabled,
            canvasWidthPt: event.canvas_width_pt ?? 540,
            canvasHeightPt: event.canvas_height_pt ?? 960,
            devicePixelRatio: event.device_pixel_ratio ?? 2,
            preferredBaseWidth: event.preferred_base_width ?? 0,
            deviceKind: event.device_kind ?? "phone",
            targetWindowID: target,
            fontZoomDelta: zoom,
            hasDefaultZoomOverride: event.has_default_zoom_override ?? false,
            defaultZoomSteps: event.default_zoom_steps ?? 2,
            heightOverflowPolicy: event.height_overflow_policy ?? 0,
            deferRestoreUntilDisconnect: event.defer_restore_until_disconnect ?? false,
            hasDisconnectGraceOverride: event.has_disconnect_grace_override ?? false,
            disconnectGraceSecs: event.disconnect_grace_secs ?? 15,
            forceRestoreAll: event.force_restore_all ?? false,
            keepDesktopVirtualDisplay: shouldHideWindows
        )
        guard generation.current == session else { return }
        input.setMobileViewportTarget(onlyMobileWindow: false, targetWindowID: 0)
        capture.onMobileViewportTargetReceived(enabled: isEnabled, targetWindowID: target)
        await capture.syncNow()
        if zoom != 0 { await sendAppList(session: session) }
    }

    /// Window 0 means the clipboard. Waits a moment, because a client sends several files one by one.
    private func receiveFile(_ file: URL, windowID: UInt32) {
        receivedFiles[windowID, default: []].append(file)
        receivedFileTasks[windowID]?.cancel()
        receivedFileTasks[windowID] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(140))
            guard let self, !Task.isCancelled else { return }
            self.receivedFileTasks[windowID] = nil
            guard let files = self.receivedFiles.removeValue(forKey: windowID), !files.isEmpty else { return }
            if windowID == 0 {
                self.clipboard.applyRemoteClipboardFiles(files)
                return
            }
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects(files as [NSURL])
            self.clipboard.ignoreCurrentPasteboardChange(forFiles: files)
            self.input.pasteDroppedFiles(windowID: windowID, fileURLs: files)
        }
    }

    private func cancelReceivedFiles() {
        receivedFileTasks.values.forEach { $0.cancel() }
        receivedFileTasks = [:]
        receivedFiles = [:]
    }

    // MARK: Hidden windows (virtual display)

    private var shouldHideWindows: Bool { isRunning && hasOpenSession && hideWindows }

    private func applyWindowHiding() {
        guard shouldHideWindows else {
            let wasHiding = capture.useVirtualDisplayMode || virtualDisplay.isActive
            capture.useVirtualDisplayMode = false
            capture.isRelocationPaused = false
            input.setVirtualDisplayID(0)
            if virtualDisplay.isActive { virtualDisplay.destroyVirtualDisplay() }
            if wasHiding { Task { await capture.syncNow() } }
            return
        }
        let isActive = capture.useVirtualDisplayMode && virtualDisplay.isActive
        capture.useVirtualDisplayMode = true
        capture.isRelocationPaused = false
        guard !isActive else { return }
        guard virtualDisplay.ensureVirtualDisplay() else {
            capture.useVirtualDisplayMode = false
            input.setVirtualDisplayID(0)
            notice = UIText.hidingFailed
            return
        }
        Task {
            guard await virtualDisplay.ensureVirtualDisplayReady(), shouldHideWindows else { return }
            input.setVirtualDisplayID(virtualDisplay.displayID)
            await capture.syncNow()
        }
    }

    /// Upstream makes and removes the display at several places. All of them end here.
    private func virtualDisplayChanged(_ displayID: CGDirectDisplayID) {
        input.setVirtualDisplayID(displayID)
        ledgerTask?.cancel()
        if displayID != 0 {
            ledger.begin(displayID: displayID)
            return
        }
        ledgerTask = Task { [weak self] in
            // `destroyVirtualDisplay` restores a second time, at most 0.72 seconds later. Ours must be the last one.
            try? await Task.sleep(for: .milliseconds(950))
            guard let self, !Task.isCancelled, !self.virtualDisplay.isActive else { return }
            self.ledger.finish()
        }
    }
}

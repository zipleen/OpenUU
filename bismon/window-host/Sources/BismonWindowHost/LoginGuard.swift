import COpenUUCore
import Foundation
import NetworkRules

/// What happened to a device that tried to connect.
enum LoginResult: String, Codable, Sendable {
    case connected, approved, denied, noAnswer, busy, wrongPassword, blocked, otherNetwork, publicNetwork
}

/// A new device with the right password that waits for a click on this Mac.
struct WaitingDevice: Equatable, Sendable {
    let id: UInt64
    let ip: String
    let name: String
}

/// Answers the core's question "may this one log in?" (bismon/patches/0011). The core asks on its own threads, before it
/// reads anything that the device sends after its password.
final class LoginGuard: @unchecked Sendable {
    enum Report: Sendable {
        case result(LoginResult, ip: String, name: String)
        case waiting(WaitingDevice)
        case waitingEnded
    }

    private struct Event: Decodable {
        let event: String
        let ip: String?
        let `internal`: Bool?
        let reason: String?
        let id: UInt64?
        let device_name: String?
        let trusted: Bool?
    }

    private let lock = NSLock()
    private var networks: NetworkList
    private var asksForNewDevices: Bool
    private var waiting: WaitingDevice?
    private var report: (@Sendable (Report) -> Void)?

    init(networks: NetworkList, asksForNewDevices: Bool) {
        self.networks = networks
        self.asksForNewDevices = asksForNewDevices
    }

    /// Call it once, before the host starts. The core keeps `self` for the life of the app.
    func install(report: @escaping @Sendable (Report) -> Void) {
        lock.withLock { self.report = report }
        _ = openuu_set_login_handler({ context, json in
            guard let context, let json else { return 0 }
            return Unmanaged<LoginGuard>.fromOpaque(context).takeUnretainedValue().answer(String(cString: json))
        }, Unmanaged.passRetained(self).toOpaque())
    }

    func setNetworks(_ list: NetworkList) { lock.withLock { networks = list } }
    func setAsksForNewDevices(_ on: Bool) { lock.withLock { asksForNewDevices = on } }

    func allows(_ address: IPAddress) -> Bool { lock.withLock { networks.contains(address) } }

    /// The click on this Mac. Also "no" when sharing stops.
    func decide(_ device: WaitingDevice, allow: Bool) {
        let isCurrent = lock.withLock {
            guard waiting == device else { return false }
            waiting = nil
            return true
        }
        guard isCurrent else { return }
        let isDone = openuu_login_decide(device.id, allow) == 0
        send(.waitingEnded)
        send(.result(isDone ? (allow ? .approved : .denied) : .noAnswer, ip: device.ip, name: device.name))
    }

    func denyWaitingDevice() {
        if let device = lock.withLock({ waiting }) { decide(device, allow: false) }
    }

    private func send(_ value: Report) { lock.withLock { report }?(value) }

    private static let refuse: Int32 = 0, allow: Int32 = 1, wait: Int32 = 2

    /// Anything that can not be read is refused.
    private func answer(_ json: String) -> Int32 {
        guard let event = try? JSONDecoder().decode(Event.self, from: Data(json.utf8)) else { return Self.refuse }
        let ip = event.ip ?? ""
        let name = Self.clean(event.device_name ?? "")
        switch event.event {
        case "address":
            guard event.internal == true else {
                send(.result(.publicNetwork, ip: ip, name: ""))
                return Self.refuse
            }
            guard let address = IPAddress(ip), allows(address) else {
                send(.result(.otherNetwork, ip: ip, name: ""))
                return Self.refuse
            }
            return Self.allow
        case "failed":
            send(.result(event.reason == "rate_limit" ? .blocked : .wrongPassword, ip: ip, name: name))
            return Self.refuse
        case "login":
            return login(event, ip: ip, name: name)
        case "gone":
            let device: WaitingDevice? = lock.withLock {
                guard let device = waiting, device.id == event.id else { return nil }
                waiting = nil
                return device
            }
            if let device {
                send(.waitingEnded)
                send(.result(.noAnswer, ip: device.ip, name: device.name))
            }
            return Self.refuse
        default:
            return Self.refuse
        }
    }

    private func login(_ event: Event, ip: String, name: String) -> Int32 {
        guard let id = event.id else { return Self.refuse }
        let device = WaitingDevice(id: id, ip: ip, name: name)
        // One question at a time: a second device tries again later.
        let verdict: Int32 = lock.withLock {
            if event.trusted == true || !asksForNewDevices { return Self.allow }
            if waiting != nil { return Self.refuse }
            waiting = device
            return Self.wait
        }
        switch verdict {
        case Self.allow: send(.result(.connected, ip: ip, name: name))
        case Self.wait: send(.waiting(device))
        default: send(.result(.busy, ip: ip, name: name))
        }
        return verdict
    }

    /// The device chooses its name: one short line, so that it can not write lines of its own in the log.
    static func clean(_ name: String) -> String {
        let hidden = CharacterSet.controlCharacters.union(.newlines).union(.illegalCharacters)
        let line = String(String.UnicodeScalarView(name.unicodeScalars.filter { !hidden.contains($0) }))
        return String(line.trimmingCharacters(in: .whitespaces).prefix(60))
    }
}

/// One line of "Recent logins" in the panel. Repeats of the same thing are counted, not listed.
struct LoginAttempt: Identifiable, Codable, Equatable {
    var id = UUID()
    var date: Date
    let ip: String
    let name: String
    let result: LoginResult
    var count = 1
}

struct LoginHistory {
    private(set) var attempts: [LoginAttempt]
    private static let limit = 30
    private static let repeatTime: TimeInterval = 60

    private static let key = "recentLogins"

    init() {
        let data = UserDefaults.standard.data(forKey: Self.key) ?? Data()
        attempts = (try? JSONDecoder().decode([LoginAttempt].self, from: data)) ?? []
    }

    /// Newest first. False: a repeat of one that is listed already.
    mutating func add(_ result: LoginResult, ip: String, name: String, now: Date = .now) -> Bool {
        if let index = attempts.firstIndex(where: {
            $0.ip == ip && $0.name == name && $0.result == result && now.timeIntervalSince($0.date) < Self.repeatTime
        }) {
            var attempt = attempts.remove(at: index)
            attempt.date = now
            attempt.count += 1
            attempts.insert(attempt, at: 0)
            return false
        }
        attempts.insert(LoginAttempt(date: now, ip: ip, name: name, result: result), at: 0)
        attempts = Array(attempts.prefix(Self.limit))
        save()
        return true
    }

    mutating func clear() {
        attempts = []
        save()
    }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(attempts), forKey: Self.key) }
}

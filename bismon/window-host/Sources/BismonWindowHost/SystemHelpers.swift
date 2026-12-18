import Darwin
import Foundation
import ServiceManagement

/// Open at login, without upstream's fallback that writes a LaunchAgent file.
enum LoginItem {
    static var isOn: Bool {
        let status = SMAppService.mainApp.status
        return status == .enabled || status == .requiresApproval
    }

    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func set(_ on: Bool) -> Bool {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return true
        } catch {
            return false
        }
    }
}

enum LocalNetwork {
    /// IPv4 addresses of the Ethernet, Wi-Fi and bridge interfaces. No VPN, no loopback, no self-assigned address.
    static func addresses() -> [String] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return [] }
        defer { freeifaddrs(first) }
        var result: [String] = []
        var next = first
        while let current = next {
            next = current.pointee.ifa_next
            guard Int32(bitPattern: current.pointee.ifa_flags) & IFF_UP != 0,
                  let address = current.pointee.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET) else { continue }
            let interface = String(cString: current.pointee.ifa_name)
            guard interface.hasPrefix("en") || interface.hasPrefix("bridge") else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(
                address, socklen_t(address.pointee.sa_len),
                &buffer, socklen_t(buffer.count), nil, 0, NI_NUMERICHOST
            ) == 0 else { continue }
            let text = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            if !text.hasPrefix("169.254."), !result.contains(text) { result.append(text) }
        }
        return result
    }
}

/// Lets control events through only for a session whose device is on the local network. The network thread of the core
/// reads and writes it, so no event can arrive before the decision.
final class PeerGate: @unchecked Sendable {
    private let lock = NSLock()
    private var openSession: UInt64?

    func set(_ session: UInt64, open: Bool) {
        lock.withLock { openSession = open ? session : nil }
    }

    func isOpen(_ session: UInt64) -> Bool {
        lock.withLock { openSession == session }
    }
}

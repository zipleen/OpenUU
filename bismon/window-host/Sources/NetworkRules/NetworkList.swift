import Darwin
import Foundation

/// An IPv4 or IPv6 address. An IPv4 address inside IPv6 ("::ffff:192.168.3.5") is the IPv4 address.
public struct IPAddress: Equatable, Sendable {
    public let bytes: [UInt8]

    public init?(_ text: String) {
        // "fe80::1%en0": the interface is not part of the address.
        let plain = String(text.prefix { $0 != "%" })
        var v4 = in_addr()
        if inet_pton(AF_INET, plain, &v4) == 1 {
            bytes = withUnsafeBytes(of: &v4) { Array($0) }
            return
        }
        var v6 = in6_addr()
        guard inet_pton(AF_INET6, plain, &v6) == 1 else { return nil }
        let all = withUnsafeBytes(of: &v6) { Array($0) }
        let isMapped = all.prefix(10).allSatisfy { $0 == 0 } && all[10] == 0xFF && all[11] == 0xFF
        bytes = isMapped ? Array(all.suffix(4)) : all
    }

    /// "192.168.3.5:50000" or "[fd00::1]:50000", as the core writes a peer.
    public init?(socketAddress: String) {
        guard let colon = socketAddress.lastIndex(of: ":") else { return nil }
        self.init(socketAddress[..<colon].trimmingCharacters(in: CharacterSet(charactersIn: "[]")))
    }

    public var isLoopback: Bool {
        bytes.count == 4 ? bytes[0] == 127 : bytes.dropLast().allSatisfy { $0 == 0 } && bytes.last == 1
    }

    public var text: String {
        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        let family = bytes.count == 4 ? AF_INET : AF_INET6
        guard inet_ntop(family, bytes, &buffer, socklen_t(buffer.count)) != nil else { return "" }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}

/// "192.168.3.0/24". One address without a length is a network of one.
public struct NetworkRange: Equatable, Sendable {
    public let address: IPAddress
    public let length: Int

    public init?(_ text: String) {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), let address = IPAddress(String(parts[0])) else { return nil }
        let most = address.bytes.count * 8
        var length = most
        if parts.count == 2 {
            guard parts[1].allSatisfy(\.isASCII), let value = Int(parts[1]), (0...most).contains(value) else { return nil }
            length = value
        }
        self.address = address
        self.length = length
    }

    public func contains(_ other: IPAddress) -> Bool {
        guard other.bytes.count == address.bytes.count else { return false }
        for index in 0..<address.bytes.count {
            let bits = min(8, max(0, length - index * 8))
            let mask = UInt8(truncatingIfNeeded: 0xFF00 >> bits)
            if address.bytes[index] & mask != other.bytes[index] & mask { return false }
        }
        return true
    }

    public func contains(_ other: NetworkRange) -> Bool { other.length >= length && contains(other.address) }
}

/// The networks whose devices may connect. It can only be as wide as `internalNetworks`, the rule of the core
/// (bismon/patches/0004): a public network is an error, not a choice.
public struct NetworkList: Equatable, Sendable {
    public enum Problem: Error, Equatable {
        case empty
        case notANetwork(String)
        case notInternal(String)
    }

    /// Private IPv4, a tailnet or WireGuard (100.64.0.0/10), link-local, and IPv6 unique local and link-local.
    public static let internalNetworks = [
        "192.168.0.0/16", "10.0.0.0/8", "172.16.0.0/12", "100.64.0.0/10", "169.254.0.0/16", "fc00::/7", "fe80::/10",
    ]

    /// Every internal network.
    public static let standard = NetworkList(entries: internalNetworks)

    public let entries: [String]
    private let ranges: [NetworkRange]

    private init(entries: [String]) {
        self.entries = entries
        ranges = entries.compactMap(NetworkRange.init)
    }

    /// One network on each line; commas and spaces also separate.
    public init(parsing text: String) throws {
        let words = text.split { $0.isWhitespace || $0 == "," }.map(String.init)
        guard !words.isEmpty else { throw Problem.empty }
        let allowed = Self.internalNetworks.compactMap(NetworkRange.init)
        for word in words {
            guard let range = NetworkRange(word) else { throw Problem.notANetwork(word) }
            guard allowed.contains(where: { $0.contains(range) }) else { throw Problem.notInternal(word) }
        }
        self.init(entries: words)
    }

    /// This Mac itself is always allowed.
    public func contains(_ address: IPAddress) -> Bool {
        address.isLoopback || ranges.contains { $0.contains(address) }
    }
}

import NetworkRules
import XCTest

final class NetworkListTests: XCTestCase {
    private func address(_ text: String) throws -> IPAddress { try XCTUnwrap(IPAddress(text), text) }

    func testTheStandardListAllowsEveryInternalNetwork() throws {
        for text in [
            "192.168.2.185", "192.168.3.5", "10.1.2.3", "172.16.0.1", "172.31.255.255", "100.64.0.1", "100.127.1.1",
            "169.254.3.4", "fd5b:b5e8::1", "fe80::1%en0", "::ffff:192.168.3.5", "127.0.0.1", "::1",
        ] {
            XCTAssertTrue(NetworkList.standard.contains(try address(text)), text)
        }
        for text in ["8.8.8.8", "172.32.0.1", "172.15.0.1", "100.128.0.1", "192.169.0.1", "198.18.0.1", "2001:8a0::1", "::ffff:8.8.8.8"] {
            XCTAssertFalse(NetworkList.standard.contains(try address(text)), text)
        }
    }

    func testAnEditedList() throws {
        let list = try NetworkList(parsing: " 192.168.2.0/24\n192.168.3.0/25, 10.0.0.7\n")
        XCTAssertEqual(list.entries, ["192.168.2.0/24", "192.168.3.0/25", "10.0.0.7"])
        for text in ["192.168.2.1", "192.168.3.127", "10.0.0.7", "127.0.0.1"] {
            XCTAssertTrue(list.contains(try address(text)), text)
        }
        for text in ["192.168.4.1", "192.168.3.128", "10.0.0.8", "fe80::1"] {
            XCTAssertFalse(list.contains(try address(text)), text)
        }
    }

    func testTheStandardListSurvivesSavingAndReading() throws {
        let text = NetworkList.standard.entries.joined(separator: "\n")
        XCTAssertEqual(try NetworkList(parsing: text), .standard)
    }

    func testWhatCanNotBeInTheList() {
        func problem(_ text: String) -> NetworkList.Problem? {
            do { _ = try NetworkList(parsing: text); return nil } catch { return error as? NetworkList.Problem }
        }
        XCTAssertEqual(problem(" \n"), .empty)
        for text in ["home", "192.168.2", "192.168.2.0/33", "192.168.2.0/", "192.168.2.0/-1", "192.168.2.0/24/1", "fd00::/129"] {
            XCTAssertEqual(problem(text), .notANetwork(text), text)
        }
        // Public, or wider than an internal network.
        for text in ["8.8.8.0/24", "0.0.0.0/0", "::/0", "192.0.0.0/8", "172.16.0.0/11", "2001:db8::/32", "198.18.0.0/15"] {
            XCTAssertEqual(problem("10.0.0.0/8 " + text), .notInternal(text), text)
        }
    }

    func testAPeerAsTheCoreWritesIt() {
        XCTAssertEqual(IPAddress(socketAddress: "192.168.3.5:50000")?.text, "192.168.3.5")
        XCTAssertEqual(IPAddress(socketAddress: "[::ffff:192.168.3.5]:50000")?.text, "192.168.3.5")
        XCTAssertEqual(IPAddress(socketAddress: "[fd00::1]:50000")?.text, "fd00::1")
        XCTAssertEqual(IPAddress(socketAddress: "[fe80::1%6]:50000")?.text, "fe80::1")
        XCTAssertNil(IPAddress(socketAddress: ""))
        XCTAssertNil(IPAddress(socketAddress: "relay"))
    }
}

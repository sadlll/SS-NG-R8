import XCTest
@testable import LANPAC

final class LANPACEntranceTests: XCTestCase {
    func testLinksForActiveLANAndTailscaleEntrances() throws {
        let interfaces = [
            LANInterface(name: "en2", address: "10.0.0.3", active: true),
            LANInterface(name: "en0", address: "192.168.1.2", active: true),
            LANInterface(name: "en1", address: "10.0.0.4", active: false)
        ] + ["lo0", "utun0", "bridge0", "enX"].map {
            LANInterface(name: $0, address: "10.0.0.1", active: true)
        }
        let entrances = LANPACEntrance.list(interfaces: interfaces, ipv4: "100.65.1.2", magicDNS: "mac.ts.net")
        XCTAssertEqual(entrances.map(\.kind), [.lan("en0"), .lan("en2"), .tailscaleIP, .magicDNS])
        XCTAssertEqual(entrances.map(\.host), ["192.168.1.2", "10.0.0.3", "100.65.1.2", "mac.ts.net"])
        for entrance in entrances {
            let links = entrance.links(serverPort: 65535, endpoint: LANProxyEndpoint(), gated: true,
                                       portFor: { $0 == .http ? 1087 : 1086 })
            let base = "http://\(entrance.host):65535/lan.pac"
            XCTAssertEqual(links.first?.url.absoluteString, base)
            for (scheme, port) in [("http", 1087), ("socks5", 1086), ("socks", 1086)] {
                for gate in [0, 1] {
                    XCTAssertTrue(links.contains {
                        $0.url.absoluteString == "\(base)?protocol=\(scheme)&port=\(port)&tailscale=\(gate)"
                            && $0.gated == (gate == 1) && $0.endpoint.protocol.rawValue == scheme
                    })
                }
            }
        }
    }
}

import XCTest
import JavaScriptCore
@testable import LANPAC

final class LANPACRendererTests: XCTestCase {
    func localPAC() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("ShadowsocksX-NG/abp.js"))
            .replacingOccurrences(of: "__SOCKS5IP__", with: "127.0.0.1")
            .replacingOccurrences(of: "__SOCKS5PORT__", with: "1086")
            .replacingOccurrences(of: "__RULES__", with: #"["||blocked.example", "@@||free.blocked.example"]"#)
    }

    func route(_ script: String, _ host: String = "blocked.example") throws -> String {
        let context = try XCTUnwrap(JSContext())
        context.exceptionHandler = { _, error in XCTFail(error?.toString() ?? "PAC exception") }
        context.evaluateScript(script)
        return try XCTUnwrap(context.objectForKeyedSubscript("FindProxyForURL")
            .call(withArguments: ["https://\(host)/", host])?.toString())
    }

    func testSharedRulesWithLocalAndLANEndpoints() throws {
        let local = try localPAC()
        let lan = try XCTUnwrap(LANPACRenderer.lan(localPAC: local, host: "192.168.1.7",
                                                   endpoint: LANProxyEndpoint(), query: [:]))
        XCTAssertEqual(try route(local), "SOCKS5 127.0.0.1:1086; SOCKS 127.0.0.1:1086; DIRECT;")
        XCTAssertEqual(try route(lan), "PROXY 192.168.1.7:1087; DIRECT;")
        for script in [local, lan] {
            XCTAssertEqual(try route(script, "free.blocked.example"), "DIRECT;")
            XCTAssertEqual(try route(script, "other.example"), "DIRECT;")
        }
    }

    func testMappedAddressAndRequestOverrides() throws {
        let local = try localPAC()
        func result(_ scheme: String, _ port: String) throws -> String {
            let lan = try XCTUnwrap(LANPACRenderer.lan(localPAC: local, host: "::ffff:10.0.0.3",
                endpoint: LANProxyEndpoint(protocol: .socks, port: 1080),
                query: ["protocol": scheme, "port": port]))
            return try route(lan)
        }
        XCTAssertEqual(try result("SoCkS5", "65535"), "SOCKS5 10.0.0.3:65535; SOCKS 10.0.0.3:65535; DIRECT;")
        XCTAssertEqual(try result("HTTP", "1"), "PROXY 10.0.0.3:1; DIRECT;")
        XCTAssertEqual(try result("socks", "8080"), "SOCKS 10.0.0.3:8080; DIRECT;")
        for invalid in ["0", "65536", "-1", "x", "+2", ""] {
            XCTAssertEqual(try result("bad", invalid), "SOCKS 10.0.0.3:1080; DIRECT;")
        }
    }
}

final class ProxyConnectionTests: XCTestCase {
    func testInternalConnectionsUseLoopbackForWildcardListeners() {
        XCTAssertEqual(localProxyHost("0.0.0.0"), "127.0.0.1")
        XCTAssertEqual(localProxyHost(""), "127.0.0.1")
        XCTAssertEqual(localProxyHost("192.168.2.3"), "192.168.2.3")
    }
}

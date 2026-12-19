import XCTest
import JavaScriptCore
@testable import LANPAC

final class LANPACRendererTests: XCTestCase {
    func testGateSettingsAndOverrides() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var gate = LANPACGate(defaults: defaults)
        XCTAssertFalse(gate.enabled)
        gate.enabled = true
        gate.domain = " mac.example. "
        gate.save(to: defaults)
        let saved = LANPACGate(defaults: defaults)
        XCTAssertEqual(saved.domain, "mac.example")
        func result(_ value: String, enabled: Bool) throws -> String {
            let script = try XCTUnwrap(LANPACRenderer.lan(localPAC: localPAC(), host: "10.0.0.1",
                endpoint: LANProxyEndpoint(), query: ["tailscale": value], domain: saved.domain, gated: enabled))
            return try route(script)
        }
        for value in ["0", "false"] {
            XCTAssertEqual(try result(value, enabled: saved.enabled), "PROXY 10.0.0.1:1087; DIRECT;")
        }
        for value in ["true", "1"] {
            XCTAssertEqual(try result(value, enabled: false), "DIRECT;")
        }
        XCTAssertEqual(try result("invalid", enabled: saved.enabled), "DIRECT;")
    }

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

    func testGateChecksClientBeforeApplyingRules() throws {
        let context = try XCTUnwrap(JSContext())
        context.exceptionHandler = { _, error in XCTFail(error?.toString() ?? "PAC exception") }
        context.evaluateScript("""
            var client = "192.168.0.1", answer = null, lookups = 0, now = 0;
            Date.now = function() { return now; };
            function myIpAddress() { return client; }
            function dnsResolve(name) { lookups++; return name === "mac.example" ? answer : null; }
            function isInNet(ip, net, mask) {
                return net === "100.64.0.0" && mask === "255.192.0.0" &&
                    ip.split('.')[0] === "100" && (ip.split('.')[1] & 192) === 64;
            }
            function request() { return FindProxyForURL("https://blocked.example/", "blocked.example"); }
        """)
        let script = try XCTUnwrap(LANPACRenderer.lan(localPAC: localPAC(), host: "10.0.0.1",
            endpoint: LANProxyEndpoint(), query: ["tailscale": "1"], domain: "mac.example"))
        context.evaluateScript(script)
        let proxied = "PROXY 10.0.0.1:1087; DIRECT;"
        XCTAssertEqual(context.evaluateScript("request()")?.toString(), "DIRECT;")
        XCTAssertEqual(context.evaluateScript("client = '100.64.0.1'; request()")?.toString(), proxied)
        XCTAssertEqual(context.evaluateScript("lookups")?.toInt32(), 1)
        XCTAssertEqual(context.evaluateScript("client = '10.0.0.2'; answer = '100.127.1.1'; now = 4999; request()")?.toString(), "DIRECT;")
        XCTAssertEqual(context.evaluateScript("lookups")?.toInt32(), 1)
        XCTAssertEqual(context.evaluateScript("now = 5001; request()")?.toString(), proxied)
        XCTAssertEqual(context.evaluateScript("answer = '100.128.1.1'; now = 9000; request()")?.toString(), proxied)
        XCTAssertEqual(context.evaluateScript("lookups")?.toInt32(), 2)
        XCTAssertEqual(context.evaluateScript("now = 10002; request()")?.toString(), "DIRECT;")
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

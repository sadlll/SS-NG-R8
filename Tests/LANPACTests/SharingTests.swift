import XCTest
@testable import LANPAC

final class SharingTests: XCTestCase {
    private let suite = UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private lazy var sharing = LANPACSharing(defaults: defaults)

    override func setUp() {
        defaults.register(defaults: ["LocalSocks5.ListenPort": 1086, "LocalHTTP.ListenPort": 1087,
                                     "PacServer.ListenPort": 8090, "LocalHTTPOn": false])
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testSavingWhileAlreadyDisabledPreservesAdvancedListeners() {
        let stale = sharing.endpoint
        defaults.set(3456, forKey: "LocalHTTP.ListenPort")
        defaults.set("127.0.0.2", forKey: "LocalHTTP.ListenAddress")
        defaults.set("127.0.0.3", forKey: "LocalSocks5.ListenAddress")
        XCTAssertTrue(sharing.save(enabled: false, endpoint: stale))
        XCTAssertEqual(sharing.endpoint.port, 3456)
        XCTAssertEqual(defaults.string(forKey: "LocalHTTP.ListenAddress"), "127.0.0.2")
        XCTAssertEqual(defaults.string(forKey: "LocalSocks5.ListenAddress"), "127.0.0.3")
    }

    func testHTTPSharingEnablesPrivoxyAndLeavesSOCKSLocal() {
        XCTAssertFalse(sharing.enabled)
        XCTAssertEqual(sharing.endpoint, LANProxyEndpoint(protocol: .http, port: 1087))
        let endpoint = LANProxyEndpoint(protocol: .http, port: 1080)
        XCTAssertTrue(sharing.save(enabled: true, endpoint: endpoint))
        XCTAssertTrue(LANPACSharing(defaults: defaults).enabled)
        XCTAssertEqual(LANPACSharing(defaults: defaults).endpoint, endpoint)
        XCTAssertEqual(defaults.string(forKey: "PacServer.ListenAddress"), "0.0.0.0")
        XCTAssertEqual(defaults.string(forKey: "LocalHTTP.ListenAddress"), "0.0.0.0")
        XCTAssertEqual(defaults.integer(forKey: "LocalHTTP.ListenPort"), 1080)
        XCTAssertTrue(defaults.bool(forKey: "LocalHTTPOn"))
        XCTAssertEqual(defaults.string(forKey: "LocalSocks5.ListenAddress"), "127.0.0.1")
        XCTAssertEqual(defaults.integer(forKey: "LocalSocks5.ListenPort"), 1086)
    }

    func testSwitchingProtocolsAndDisablingRetainsEachListenerPort() {
        let http = LANProxyEndpoint(protocol: .http, port: 1080)
        XCTAssertTrue(sharing.save(enabled: true, endpoint: http))
        for scheme in [LANProxyProtocol.socks5, .socks] {
            let socks = LANProxyEndpoint(protocol: scheme, port: 65535)
            XCTAssertTrue(sharing.save(enabled: true, endpoint: socks))
            XCTAssertEqual(sharing.endpoint, socks)
            XCTAssertEqual(defaults.string(forKey: "LocalSocks5.ListenAddress"), "0.0.0.0")
            XCTAssertEqual(defaults.string(forKey: "LocalHTTP.ListenAddress"), "127.0.0.1")
            XCTAssertEqual(sharing.port(for: .http), 1080)
            XCTAssertTrue(sharing.save(enabled: true, endpoint: http))
            XCTAssertEqual(sharing.port(for: .socks5), 65535)
            XCTAssertEqual(defaults.string(forKey: "LocalSocks5.ListenAddress"), "127.0.0.1")
        }
        XCTAssertTrue(sharing.save(enabled: false, endpoint: http))
        XCTAssertFalse(sharing.enabled)
        for service in ["LocalHTTP", "LocalSocks5", "PacServer"] {
            XCTAssertEqual(defaults.string(forKey: service + ".ListenAddress"), "127.0.0.1")
        }
        XCTAssertEqual(sharing.endpoint, http)
        XCTAssertEqual(defaults.integer(forKey: "LocalSocks5.ListenPort"), 65535)
    }

    func testInvalidOrOccupiedPortLeavesCurrentSharingUntouched() {
        let active = LANProxyEndpoint(protocol: .socks, port: 1080)
        XCTAssertTrue(sharing.save(enabled: true, endpoint: active))
        for port in [0, 65536, 1080, 8090] {
            XCTAssertFalse(sharing.save(enabled: true, endpoint: .init(protocol: .http, port: port)))
            XCTAssertEqual(sharing.endpoint, active)
            XCTAssertFalse(defaults.bool(forKey: "LocalHTTPOn"))
        }
    }

    func testPACRunsOnlyWhenOnAndNeededForLocalAutoModeOrSharing() {
        for enabled in [false, true] {
            XCTAssertTrue(sharing.save(enabled: enabled, endpoint: sharing.endpoint))
            for on in [true, false] {
                defaults.set(on, forKey: "ShadowsocksOn")
                for mode in ["auto", "manual", "global", "whiteList"] {
                    defaults.set(mode, forKey: "ShadowsocksRunningMode")
                    XCTAssertEqual(sharing.shouldRunPAC, on && (mode == "auto" || enabled))
                }
            }
        }
    }

    func testSharingTracksAdvancedPortEditsAndReassertsListenerScope() {
        XCTAssertTrue(sharing.save(enabled: true, endpoint: sharing.endpoint))
        defaults.set(3456, forKey: "LocalHTTP.ListenPort")
        defaults.set(false, forKey: "LocalHTTPOn")
        defaults.set("0.0.0.0", forKey: "LocalSocks5.ListenAddress")
        sharing.reconcile()
        XCTAssertEqual(sharing.endpoint.port, 3456)
        XCTAssertTrue(defaults.bool(forKey: "LocalHTTPOn"))
        XCTAssertEqual(defaults.string(forKey: "LocalSocks5.ListenAddress"), "127.0.0.1")
    }

    func testCanAlwaysStopSharingAfterAdvancedSettingsCreateAConflict() {
        XCTAssertTrue(sharing.save(enabled: true, endpoint: sharing.endpoint))
        defaults.set(1087, forKey: "PacServer.ListenPort")
        XCTAssertTrue(sharing.save(enabled: false, endpoint: sharing.endpoint))
        XCTAssertFalse(sharing.enabled)
        XCTAssertEqual(defaults.string(forKey: "LocalHTTP.ListenAddress"), "127.0.0.1")
        XCTAssertEqual(defaults.string(forKey: "PacServer.ListenAddress"), "127.0.0.1")
    }
}

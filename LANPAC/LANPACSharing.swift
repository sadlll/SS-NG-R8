import Foundation

struct LANPACSharing {
    let defaults: UserDefaults

    var enabled: Bool { defaults.bool(forKey: "LANPAC.Enabled") }

    var shouldRunPAC: Bool {
        defaults.bool(forKey: "ShadowsocksOn") && (enabled || defaults.string(forKey: "ShadowsocksRunningMode") == "auto")
    }

    var endpoint: LANProxyEndpoint {
        let scheme = LANProxyProtocol(rawValue: defaults.string(forKey: "LANPAC.Protocol") ?? "") ?? .http
        return LANProxyEndpoint(protocol: scheme, port: port(for: scheme))
    }

    func port(for scheme: LANProxyProtocol) -> Int {
        let value = defaults.integer(forKey: scheme == .http ? "LocalHTTP.ListenPort" : "LocalSocks5.ListenPort")
        return (1...65535).contains(value) ? value : (scheme == .http ? 1087 : 1086)
    }

    func accepts(_ endpoint: LANProxyEndpoint) -> Bool {
        let http = endpoint.protocol == .http
        return (1...65535).contains(endpoint.port)
            && endpoint.port != port(for: http ? .socks5 : .http)
            && endpoint.port != defaults.integer(forKey: "PacServer.ListenPort")
    }

    func save(enabled: Bool, endpoint: LANProxyEndpoint) -> Bool {
        let valid = accepts(endpoint)
        // A conflicting edit must never prevent closing the shared listeners.
        guard !enabled || valid else { return false }
        defaults.set(enabled, forKey: "LANPAC.Enabled")
        if valid {
            defaults.set(endpoint.protocol.rawValue, forKey: "LANPAC.Protocol")
            defaults.set(endpoint.port, forKey: endpoint.protocol == .http ? "LocalHTTP.ListenPort" : "LocalSocks5.ListenPort")
        }
        updateListeners()
        return true
    }

    func reconcile() {
        if enabled { updateListeners() }
    }

    private func updateListeners() {
        let http = endpoint.protocol == .http
        defaults.set(enabled ? "0.0.0.0" : "127.0.0.1", forKey: "PacServer.ListenAddress")
        defaults.set(enabled && http ? "0.0.0.0" : "127.0.0.1", forKey: "LocalHTTP.ListenAddress")
        defaults.set(enabled && !http ? "0.0.0.0" : "127.0.0.1", forKey: "LocalSocks5.ListenAddress")
        if enabled && http { defaults.set(true, forKey: "LocalHTTPOn") }
    }
}

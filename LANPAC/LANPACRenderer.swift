import Foundation

enum LANProxyProtocol: String, CaseIterable {
    case http, socks5, socks
}

struct LANProxyEndpoint: Equatable {
    var `protocol`: LANProxyProtocol = .http
    var port = 1087
}

enum LANPACRenderer {
    // The generated abp.js is the atomic snapshot of both the rules and matcher.
    // Replace the proxy declaration and optionally gate the entry point, leaving rule text untouched.
    static func lan(localPAC: String, host: String, endpoint: LANProxyEndpoint,
                    query: [String: String], domain: String = "", gated: Bool = false) -> String? {
        guard let declaration = localPAC.range(of: #"(?m)^var proxy = "[^"\n]*";"#,
                                               options: .regularExpression) else { return nil }
        let scheme = query["protocol"].flatMap { LANProxyProtocol(rawValue: $0.lowercased()) }
            ?? endpoint.protocol
        var port = endpoint.port
        if let value = query["port"], value.utf8.allSatisfy({ (48...57).contains($0) }),
           let override = UInt16(value), override > 0 {
            port = Int(override)
        }
        let ip = host.lowercased().hasPrefix("::ffff:") ? String(host.dropFirst(7)) : host
        let address = ip.contains(":") ? "[\(ip)]:\(port)" : "\(ip):\(port)"
        let directive: String
        switch scheme {
        case .http: directive = "PROXY \(address); DIRECT;"
        case .socks5: directive = "SOCKS5 \(address); SOCKS \(address); DIRECT;"
        case .socks: directive = "SOCKS \(address); DIRECT;"
        }
        var script = localPAC.replacingCharacters(in: declaration, with: "var proxy = \"\(directive)\";")
        switch query["tailscale"]?.lowercased() {
        case "0", "false": return script
        case "1", "true": break
        default: if !gated { return script }
        }
        guard let entry = script.range(of: "\nfunction FindProxyForURL(url, host) {", options: .backwards),
              let name = try? JSONEncoder().encode(domain) else { return nil }
        script.insert(contentsOf: "\n  if (!onTailscale()) return direct;", at: entry.upperBound)
        return script + """

        var probedAt = null, probePassed = false;
        function onTailscale() {
          function inRange(ip) {
            return ip && isInNet(ip, "100.64.0.0", "255.192.0.0");
          }
          try {
            if (inRange(myIpAddress())) return true;
          } catch (e) {}
          var domain = \(String(decoding: name, as: UTF8.self));
          if (!domain) return false;
          var now = Date.now();
          if (probedAt === null || now < probedAt || now - probedAt >= 5000) {
            probedAt = now;
            probePassed = false;
            try { probePassed = !!inRange(dnsResolve(domain)); } catch (e) {}
          }
          return probePassed;
        }
        """
    }
}

// The wildcard address is valid for binding, but local clients need a destination.
func localProxyHost(_ address: String) -> String {
    address.isEmpty || address == "0.0.0.0" ? "127.0.0.1" : address
}

struct LANPACGate {
    var enabled: Bool
    var domain: String

    init(defaults: UserDefaults) {
        enabled = defaults.bool(forKey: "LANPAC.Tailscale")
        domain = defaults.string(forKey: "LANPAC.ProbeDomain") ?? ""
    }

    func save(to defaults: UserDefaults) {
        defaults.set(enabled, forKey: "LANPAC.Tailscale")
        var name = domain.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.hasSuffix(".") { name.removeLast() }
        defaults.set(name, forKey: "LANPAC.ProbeDomain")
    }
}

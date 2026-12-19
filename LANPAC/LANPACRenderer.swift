import Foundation

enum LANProxyProtocol: String {
    case http, socks5, socks
}

struct LANProxyEndpoint: Equatable {
    var `protocol`: LANProxyProtocol = .http
    var port = 1087
}

enum LANPACRenderer {
    // The generated abp.js is the atomic snapshot of both the rules and matcher.
    // Only replace the template's proxy declaration, leaving rule text untouched.
    static func lan(localPAC: String, host: String, endpoint: LANProxyEndpoint,
                    query: [String: String]) -> String? {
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
        return localPAC.replacingCharacters(in: declaration, with: "var proxy = \"\(directive)\";")
    }
}

// The wildcard address is valid for binding, but local clients need a destination.
func localProxyHost(_ address: String) -> String {
    address.isEmpty || address == "0.0.0.0" ? "127.0.0.1" : address
}

import Foundation

@objc public final class PACServer: NSObject {
    @objc public static func render(_ data: Data, host: String, query: [String: String]?) -> Data? {
        guard let local = String(data: data, encoding: .utf8) else { return nil }
        let defaults = UserDefaults.standard
        let scheme = defaults.string(forKey: "LANPAC.Protocol")?.lowercased() ?? ""
        let port = defaults.integer(forKey: "LANPAC.Port")
        let endpoint = LANProxyEndpoint(protocol: LANProxyProtocol(rawValue: scheme) ?? .http,
                                        port: (1...65535).contains(port) ? port : 1087)
        return LANPACRenderer.lan(localPAC: local, host: host, endpoint: endpoint,
                                  query: query ?? [:])?.data(using: .utf8)
    }
}

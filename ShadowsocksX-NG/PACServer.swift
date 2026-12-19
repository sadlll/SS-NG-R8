import Foundation

@objc public final class PACServer: NSObject {
    @objc public static func render(_ data: Data, host: String, query: [String: String]?) -> Data? {
        guard let local = String(data: data, encoding: .utf8) else { return nil }
        let defaults = UserDefaults.standard
        let endpoint = LANPACSharing(defaults: defaults).endpoint
        return LANPACRenderer.lan(localPAC: local, host: host, endpoint: endpoint,
                                  query: query ?? [:])?.data(using: .utf8)
    }
}

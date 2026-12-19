import Foundation

@objc public final class PACServer: NSObject {
    private static let lock = NSLock()
    private static var discoveredName = ""

    static func updateMagicDNS(_ name: String?) {
        lock.withLock { discoveredName = name ?? "" }
    }

    @objc public static func render(_ data: Data, host: String, query: [String: String]?) -> Data? {
        guard let local = String(data: data, encoding: .utf8) else { return nil }
        let defaults = UserDefaults.standard
        let endpoint = LANPACSharing(defaults: defaults).endpoint
        let gate = LANPACGate(defaults: defaults)
        let domain = gate.domain.isEmpty ? lock.withLock { discoveredName } : gate.domain
        return LANPACRenderer.lan(localPAC: local, host: host, endpoint: endpoint,
                                  query: query ?? [:], domain: domain, gated: gate.enabled)?.data(using: .utf8)
    }
}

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

// App updates and concurrent HTTP requests publish the same atomic Local PAC.
extension PACServer {
    private struct Rules: Equatable {
        let user: Data
        let gfw: Data
        let host: String
        let port: Int

        func script() throws -> Data {
            guard let decoded = Data(base64Encoded: gfw, options: .ignoreUnknownCharacters),
                  let list = String(data: decoded, encoding: .utf8),
                  let text = String(data: user, encoding: .utf8),
                  let template = Bundle.main.url(forResource: "abp", withExtension: "js")
            else { throw CocoaError(.fileReadCorruptFile) }
            let overrides = text.components(separatedBy: .newlines)
            let existing = Set(overrides)
            let merged = overrides + list.components(separatedBy: .newlines).filter {
                !existing.contains(String($0.drop(while: { $0 == "@" || $0 == "|" })))
            }
            let rules = merged.filter { !$0.isEmpty && !$0.hasPrefix("!") && !$0.hasPrefix("[") }
            let json = try JSONSerialization.data(withJSONObject: rules, options: .prettyPrinted)
            let script = try String(contentsOf: template, encoding: .utf8)
                .replacingOccurrences(of: "__SOCKS5PORT__", with: String(port))
                .replacingOccurrences(of: "__SOCKS5IP__", with: host)
                .replacingOccurrences(of: "__RULES__", with: String(decoding: json, as: UTF8.self))
            return Data(script.utf8)
        }
    }

    private static let rulesLock = NSLock()
    private static var published: Rules?

    @objc public static func localPAC() -> Data? {
        rulesLock.withLock {
            let dir = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".ShadowsocksX-NG")
            let output = dir.appendingPathComponent("gfwlist.js")
            let defaults = UserDefaults.standard
            do {
                let rules = Rules(user: try Data(contentsOf: dir.appendingPathComponent("user-rule.txt")),
                                  gfw: try Data(contentsOf: dir.appendingPathComponent("gfwlist.txt")),
                                  host: localProxyHost(defaults.string(forKey: "LocalSocks5.ListenAddress") ?? ""),
                                  port: defaults.integer(forKey: "LocalSocks5.ListenPort"))
                if rules == published, let data = try? Data(contentsOf: output) { return data }
                let data = try rules.script()
                try data.write(to: output, options: .atomic)
                published = rules
                return data
            } catch {
                NSLog("PAC generation failed: %@", error.localizedDescription)
                return nil
            }
        }
    }
}

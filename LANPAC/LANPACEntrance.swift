import Foundation
import Darwin

struct LANInterface {
    let name: String
    let address: String
    let active: Bool

    static func snapshot() -> [LANInterface] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return [] }
        defer { freeifaddrs(first) }
        var interfaces: [LANInterface] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let item = cursor?.pointee {
            cursor = item.ifa_next
            guard let address = item.ifa_addr, address.pointee.sa_family == AF_INET else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host,
                              socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let mask = UInt32(IFF_UP | IFF_RUNNING | IFF_LOOPBACK | IFF_POINTOPOINT)
            interfaces.append(LANInterface(name: String(cString: item.ifa_name), address: String(cString: host),
                active: item.ifa_flags & mask == UInt32(IFF_UP | IFF_RUNNING)))
        }
        return interfaces
    }
}

struct LANPACLink {
    let url: URL
    let endpoint: LANProxyEndpoint
    let gated: Bool
}

struct LANPACEntrance {
    enum Kind: Equatable {
        case lan(String), tailscaleIP, magicDNS
    }

    let kind: Kind
    let host: String

    static func list(interfaces: [LANInterface], ipv4: String?, magicDNS: String?) -> [LANPACEntrance] {
        var entrances = interfaces.filter {
            $0.active && $0.name.range(of: "^en[0-9]+$", options: .regularExpression) != nil
        }.sorted {
            $0.name == $1.name ? $0.address < $1.address : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }.map { LANPACEntrance(kind: .lan($0.name), host: $0.address) }
        if let ipv4 { entrances.append(LANPACEntrance(kind: .tailscaleIP, host: ipv4)) }
        if let magicDNS { entrances.append(LANPACEntrance(kind: .magicDNS, host: magicDNS)) }
        return entrances
    }

    func links(serverPort: Int, endpoint: LANProxyEndpoint, gated: Bool,
               httpPort: Int, socksPort: Int) -> [LANPACLink] {
        var components = URLComponents()
        components.scheme = "http"
        components.host = host
        components.port = serverPort
        components.path = "/lan.pac"
        guard let url = components.url else { return [] }
        var links = [LANPACLink(url: url, endpoint: endpoint, gated: gated)]
        for scheme in [LANProxyProtocol.http, .socks5, .socks] {
            let port = scheme == .http ? httpPort : socksPort
            let proxy = LANProxyEndpoint(protocol: scheme, port: port)
            for gate in [false, true] {
                components.queryItems = [URLQueryItem(name: "protocol", value: scheme.rawValue),
                                         URLQueryItem(name: "port", value: String(port)),
                                         URLQueryItem(name: "tailscale", value: gate ? "1" : "0")]
                if let url = components.url {
                    links.append(LANPACLink(url: url, endpoint: proxy, gated: gate))
                }
            }
        }
        return links
    }
}

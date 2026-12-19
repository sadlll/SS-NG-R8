import Cocoa

// Exercise the AppKit bindings without starting the app or changing the system proxy.
@MainActor
func checkLANPACWindow() {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(true, forKey: USERDEFAULTS_SHADOWSOCKS_ON)
    defaults.set(45000, forKey: USERDEFAULTS_PAC_SERVER_LISTEN_PORT)
    var available = true
    let controller = LANPACWindowController(defaults: defaults, ensureServer: { available }) { complete in
        complete(TailscaleSelf(), [.init(kind: .lan("en0"), host: "192.168.1.2")])
    }
    var copied: URL?
    var qr: URL?
    controller.copyLink = { copied = $0 }
    controller.showQR = { qr = $0 }

    func views(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(views)
    }
    func controls<T: NSView>(_ type: T.Type) -> [T] {
        views(controller.window!.contentView!).compactMap { $0 as? T }
    }
    func click(_ title: String) {
        guard let button = controls(NSButton.self).first(where: { $0.title == title }) else {
            preconditionFailure("Missing control: \(title)")
        }
        button.performClick(nil)
    }

    let sharing = LANPACSharing(defaults: defaults)
    click("局域网 PAC 共享")
    precondition(sharing.enabled)
    click("刷新")
    precondition(controls(NSTextField.self).contains { $0.stringValue.contains("未检测到 MagicDNS") })
    let port = controls(NSTextField.self).first { $0.stringValue == "1087" }!
    port.stringValue = "45000"
    click("应用")
    precondition(sharing.endpoint.port == 1087)
    port.stringValue = "65535"
    click("仅当设备开启 Tailscale 时使用代理")
    click("应用")
    precondition(sharing.endpoint.port == 65535 && LANPACGate(defaults: defaults).enabled)
    click("刷新")
    precondition(controls(NSTextField.self).contains { $0.stringValue.contains("未检测到 MagicDNS") })
    click("复制")
    click("二维码")
    precondition(copied?.absoluteString == "http://192.168.1.2:45000/lan.pac" && qr == copied)
    precondition(controls(NSButton.self).filter { $0.title == "复制" }.count == 7)
    available = false
    click("刷新")
    precondition(!controls(NSButton.self).contains { ["复制", "二维码"].contains($0.title) })
    precondition(controls(NSTextField.self).contains { $0.stringValue.contains("无法启动 PAC") })
    port.stringValue = "-1"
    click("局域网 PAC 共享")
    precondition(!sharing.enabled && sharing.endpoint.port == 65535)
    print("LAN PAC window check passed")
}

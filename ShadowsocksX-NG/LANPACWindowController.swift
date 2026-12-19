import Cocoa

final class LANPACWindowController: NSWindowController, NSTextFieldDelegate {
    static var serverError: String { "Cannot start PAC server. Check the PAC port in Advanced Settings.".localized }
    private let ensureServer: () -> Bool
    private let sharing: LANPACSharing
    private let toggle = NSButton(checkboxWithTitle: "LAN PAC Sharing".localized, target: nil, action: nil)
    private let stack = NSStackView()

    private let schemes = LANProxyProtocol.allCases
    private let scheme = NSPopUpButton()
    private let port = NSTextField()
    private let gate = NSButton(checkboxWithTitle: "Require Tailscale for proxy routing".localized, target: nil, action: nil)
    private let probe = NSTextField()
    private let dns = NSTextField(labelWithString: "")
    private let error = NSTextField(labelWithString: "")
    private var magicDNS: String?

    var copyLink: ((URL) -> Void)?
    var showQR: ((URL) -> Void)?
    private let rows = LinkList()
    private let refreshButton = NSButton(title: "Refresh".localized, target: nil, action: nil)
    private var entrances: [LANPACEntrance] = []

    typealias Discovery = (@escaping (TailscaleSelf, [LANPACEntrance]) -> Void) -> Void
    private let discover: Discovery

    init(defaults: UserDefaults, ensureServer: @escaping () -> Bool, discover: @escaping Discovery) {
        self.ensureServer = ensureServer
        self.discover = discover
        sharing = LANPACSharing(defaults: defaults)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 550),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "LAN PAC".localized
        window.contentMinSize = window.contentLayoutRect.size
        window.center()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        window.contentView = stack
        toggle.target = self
        toggle.action = #selector(toggleSharing)
        stack.addArrangedSubview(toggle)
        scheme.addItems(withTitles: schemes.map { $0.rawValue.uppercased() })
        scheme.target = self
        scheme.action = #selector(selectProtocol)
        port.widthAnchor.constraint(equalToConstant: 85).isActive = true
        error.textColor = .systemRed
        stack.addArrangedSubview(NSStackView(views: [
            NSTextField(labelWithString: "Proxy".localized), scheme,
            NSTextField(labelWithString: "Port".localized), port, error
        ]))
        gate.target = self
        gate.action = #selector(updateDNS)
        stack.addArrangedSubview(gate)
        probe.placeholderString = "Automatic".localized
        probe.widthAnchor.constraint(equalToConstant: 330).isActive = true
        probe.delegate = self
        stack.addArrangedSubview(NSStackView(views: [
            NSTextField(labelWithString: "Probe domain".localized), probe,
            NSButton(title: "Apply".localized, target: self, action: #selector(apply))
        ]))
        stack.addArrangedSubview(dns)
        refreshButton.target = self
        refreshButton.action = #selector(refresh)
        stack.addArrangedSubview(NSStackView(views: [
            NSTextField(labelWithString: "Saved links".localized), refreshButton,
            NSTextField(labelWithString: "Other protocols require a reachable proxy on the indicated port.".localized)
        ]))
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        rows.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = rows
        stack.addArrangedSubview(scroll)
        let notice = NSTextField(wrappingLabelWithString:
            "Sharing opens the PAC and selected proxy ports on all interfaces without authentication. Avoid public Wi-Fi. Allow incoming connections through the macOS firewall on trusted networks.".localized)
        stack.addArrangedSubview(notice)
        NSLayoutConstraint.activate([
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
            notice.widthAnchor.constraint(equalTo: scroll.widthAnchor),
            dns.widthAnchor.constraint(equalTo: scroll.widthAnchor),
            rows.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            rows.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            rows.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor)
        ])
        dns.lineBreakMode = .byTruncatingMiddle
        loadSettings()
        renderLinks()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func loadSettings() {
        toggle.state = sharing.enabled ? .on : .off
        scheme.selectItem(withTitle: sharing.endpoint.protocol.rawValue.uppercased())
        selectProtocol()
        let saved = LANPACGate(defaults: sharing.defaults)
        gate.state = saved.enabled ? .on : .off
        probe.stringValue = saved.domain
        updateDNS()
    }

    @objc private func selectProtocol() {
        port.stringValue = String(sharing.port(for: schemes[scheme.indexOfSelectedItem]))
        error.stringValue = ""
    }

    func controlTextDidChange(_ obj: Notification) { updateDNS() }

    @objc private func updateDNS() {
        let missing = magicDNS == nil &&
            probe.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        dns.textColor = missing ? .systemOrange : .secondaryLabelColor
        dns.stringValue = missing ? "No MagicDNS detected. Gated links can only check the client IP. Enter a probe domain.".localized
            : "MagicDNS • " + (magicDNS ?? "Unavailable".localized)
    }

    @objc private func toggleSharing() {
        if toggle.state == .on {
            apply()
        } else {
            _ = sharing.save(enabled: false, endpoint: sharing.endpoint)
            settingsChanged()
        }
    }

    @objc private func apply() {
        let scheme = schemes[scheme.indexOfSelectedItem]
        let endpoint = LANProxyEndpoint(protocol: scheme, port: Int(port.stringValue) ?? 0)
        let listenersChanged = toggle.state == .on && (!sharing.enabled || endpoint != sharing.endpoint)
        guard sharing.accepts(endpoint),
              sharing.save(enabled: toggle.state == .on, endpoint: endpoint) else {
            toggle.state = sharing.enabled ? .on : .off
            error.stringValue = "Choose a free port from 1 to 65535.".localized
            return
        }
        var saved = LANPACGate(defaults: sharing.defaults)
        saved.enabled = gate.state == .on
        saved.domain = probe.stringValue
        saved.save(to: sharing.defaults)
        if listenersChanged {
            settingsChanged()
        } else {
            renderLinks()
        }
    }

    private func settingsChanged() {
        loadSettings()
        renderLinks()
        NotificationCenter.default.post(name: NOTIFY_ADV_CONF_CHANGED, object: self)
    }

    @objc func refresh() {
        refreshButton.isEnabled = false
        discover { [weak self] status, entrances in
            guard let self else { return }
            self.refreshButton.isEnabled = true
            self.entrances = entrances
            self.magicDNS = status.magicDNS
            self.updateDNS()
            self.renderLinks()
        }
    }

    func renderLinks() {
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if !sharing.enabled || !sharing.shouldRunPAC || entrances.isEmpty {
            let message = !sharing.enabled ? "Enable LAN PAC Sharing to get links.".localized
                : !sharing.shouldRunPAC ? "Turn on Shadowsocks first.".localized
                : "No network addresses found. Check Wi-Fi or Tailscale and refresh.".localized
            rows.addArrangedSubview(NSTextField(labelWithString: message))
            return
        }
        guard ensureServer() else {
            let failure = NSTextField(labelWithString: Self.serverError)
            failure.textColor = .systemRed
            rows.addArrangedSubview(failure)
            return
        }
        for entrance in entrances {
            let name: String
            switch entrance.kind {
            case .lan(let device): name = device
            case .tailscaleIP: name = "Tailscale"
            case .magicDNS: name = "MagicDNS"
            }
            let heading = NSTextField(labelWithString: name + "  •  " + entrance.host)
            heading.font = .boldSystemFont(ofSize: 13)
            heading.lineBreakMode = .byTruncatingMiddle
            rows.addArrangedSubview(heading)
            heading.widthAnchor.constraint(lessThanOrEqualTo: rows.widthAnchor, constant: -20).isActive = true
            for link in sharing.links(for: entrance) {
                let proxy = link.endpoint
                let label = link.url.query == nil ? "Default".localized :
                    "\(proxy.protocol.rawValue.uppercased()) :\(proxy.port)"
                let gate = link.gated ? "Tailscale required".localized : "No gate".localized
                let text = NSTextField(labelWithString: label + "  •  " + gate)
                let url = NSTextField(labelWithString: link.url.absoluteString)
                url.font = .systemFont(ofSize: 11)
                url.textColor = .secondaryLabelColor
                url.lineBreakMode = .byTruncatingMiddle
                url.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                url.setContentHuggingPriority(.defaultLow, for: .horizontal)
                url.toolTip = url.stringValue
                let row = NSStackView(views: [text, url,
                    LinkButton("Copy".localized, link.url, copyLink),
                    LinkButton("QR Code".localized, link.url, showQR)])
                row.distribution = .fill
                rows.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: rows.widthAnchor, constant: -20).isActive = true
            }
        }
    }
}

extension LANPACSharing {
    func links(for entrance: LANPACEntrance) -> [LANPACLink] {
        entrance.links(serverPort: defaults.integer(forKey: USERDEFAULTS_PAC_SERVER_LISTEN_PORT),
                       endpoint: endpoint, gated: LANPACGate(defaults: defaults).enabled,
                       portFor: port(for:))
    }
}

private final class LinkList: NSStackView {
    override var isFlipped: Bool { true }
}

private final class LinkButton: NSButton {
    private let perform: () -> Void

    init(_ title: String, _ url: URL, _ handler: ((URL) -> Void)?) {
        perform = { handler?(url) }
        super.init(frame: .zero)
        self.title = title
        bezelStyle = .rounded
        target = self
        action = #selector(run)
    }

    required init?(coder: NSCoder) { fatalError() }
    @objc private func run() { perform() }
}

import NetworkExtension
import QuietboxFFI
import QuietboxShared

/// Runs the proxy inside the extension and points the system's HTTP proxy and DNS at it. No packets
/// are routed through the tunnel: iOS has no raw sockets to send rewritten ones with.
final class PacketTunnelProvider: NEPacketTunnelProvider {
    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        let conf = (protocolConfiguration as? NETunnelProviderProtocol)?.providerConfiguration
        let port = (conf?["port"] as? NSNumber)?.uint16Value ?? Shared.defaultPort
        let path = Shared.configPath
        Shared.setLanguage()
        Shared.raiseFileLimit()
        if let message = qbTake(qb_proxy_start(path, port, nil, nil)) {
            return completionHandler(NSError(domain: "quietbox", code: 1, userInfo: [NSLocalizedDescriptionKey: message]))
        }

        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        settings.ipv4Settings = NEIPv4Settings(addresses: ["10.111.0.2"], subnetMasks: ["255.255.255.255"])
        let proxy = NEProxySettings()
        proxy.httpEnabled = true
        proxy.httpsEnabled = true
        proxy.httpServer = NEProxyServer(address: "127.0.0.1", port: Int(port))
        proxy.httpsServer = NEProxyServer(address: "127.0.0.1", port: Int(port))
        proxy.excludeSimpleHostnames = true
        proxy.matchDomains = [""]
        settings.proxySettings = proxy
        settings.dnsSettings = Self.dns(path)
        setTunnelNetworkSettings(settings) { error in
            if error != nil { qb_proxy_stop() }
            Shared.isRunning = error == nil
            completionHandler(error)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        qb_proxy_stop()
        Shared.isRunning = false
        completionHandler()
    }

    /// The selected server as system DNS, for apps that do not use the proxy.
    private static func dns(_ path: String) -> NEDNSSettings? {
        struct Reply: Decodable {
            struct Config: Decodable { let dns_server: String }
            let ok: Config
        }
        guard let json = qbTake(qb_config_load(path)),
              let spec = try? JSONDecoder().decode(Reply.self, from: Data(json.utf8)).ok.dns_server
        else { return nil }
        let url = URL(string: spec.contains("://") ? spec : "udp://\(spec)")
        // shortcut: servers given by name stay proxy-only, resolve them here if custom ones need it
        guard let url, let host = url.host, host.allSatisfy({ $0.isHexDigit || $0 == "." || $0 == ":" }) else { return nil }
        let settings: NEDNSSettings
        switch url.scheme {
        case "https":
            let doh = NEDNSOverHTTPSSettings(servers: [host])
            doh.serverURL = url
            settings = doh
        case "tls":
            let dot = NEDNSOverTLSSettings(servers: [host])
            dot.serverName = host
            settings = dot
        default:
            settings = NEDNSSettings(servers: [host])
        }
        settings.matchDomains = [""]
        return settings
    }
}

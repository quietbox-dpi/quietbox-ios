import AVFoundation
import NetworkExtension
import QuietboxFFI
import QuietboxShared

/// Starts the system-wide tunnel if this build may have one, the local proxy otherwise.
@MainActor
final class TunnelManager: ObservableObject {
    enum Mode { case tunnel, proxy }

    @Published private(set) var mode: Mode
    @Published private(set) var running = false
    @Published private(set) var message: String?
    @Published var port: UInt16 {
        didSet { UserDefaults.standard.set(Int(port), forKey: "port") }
    }

    private var manager: NETunnelProviderManager?
    private let keepAlive = KeepAlive()

    /// The extension is only in paid builds; a profile without the entitlement means it was signed away.
    private static let tunnelID: String? = {
        guard let dir = Bundle.main.builtInPlugInsURL?.appendingPathComponent("QuietboxTunnel.appex"),
              let id = Bundle(url: dir)?.bundleIdentifier else { return nil }
        if let e = Shared.profileEntitlements, e["com.apple.developer.networking.networkextension"] == nil { return nil }
        return id
    }()

    init() {
        mode = Self.tunnelID == nil ? .proxy : .tunnel
        let saved = UserDefaults.standard.integer(forKey: "port")
        port = UInt16(exactly: saved).flatMap { $0 >= 1024 ? $0 : nil } ?? Shared.defaultPort
        if mode == .tunnel {
            NotificationCenter.default.addObserver(forName: .NEVPNStatusDidChange, object: nil, queue: .main) { [weak self] n in
                guard let status = (n.object as? NEVPNConnection)?.status else { return }
                Task { @MainActor in self?.running = status == .connected }
            }
            Task {
                manager = try? await NETunnelProviderManager.loadAllFromPreferences().first
                running = manager?.connection.status == .connected
            }
        }
    }

    func start() async {
        message = nil
        if mode == .tunnel, let id = Self.tunnelID {
            do {
                return try await startTunnel(id)
            } catch {
                mode = .proxy
                message = "Sistem tüneli başlatılamadı, yerel proxy kullanılıyor: \(error.localizedDescription)"
            }
        }
        if let failure = qbTake(qb_proxy_start(Shared.configPath, port, nil, nil)) {
            message = failure
            running = false
        } else {
            running = true
            keepAlive.start()
        }
    }

    func stop() {
        if mode == .tunnel {
            manager?.connection.stopVPNTunnel()
        } else {
            qb_proxy_stop()
            keepAlive.stop()
            running = false
        }
    }

    func restart() async {
        guard running else { return }
        stop()
        if mode == .tunnel {
            // startVPNTunnel is ignored while the old one is still going down
            for _ in 0..<50 where manager?.connection.status != .disconnected {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        await start()
    }

    private func startTunnel(_ id: String) async throws {
        let m = try await NETunnelProviderManager.loadAllFromPreferences().first ?? NETunnelProviderManager()
        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = id
        proto.serverAddress = "127.0.0.1"
        proto.providerConfiguration = ["port": Int(port)]
        m.protocolConfiguration = proto
        m.localizedDescription = "quietbox"
        m.isEnabled = true
        try await m.saveToPreferences()
        try await m.loadFromPreferences()
        manager = m
        try m.connection.startVPNTunnel()
    }
}

/// iOS suspends a background app, and the proxy with it, unless it is playing audio. So play silence.
private final class KeepAlive {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var observer: NSObjectProtocol?

    init() {
        engine.attach(player)
    }

    func start() {
        play()
        // a call or another app's audio stops the engine
        observer = observer ?? NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] n in
            let ended = AVAudioSession.InterruptionType.ended.rawValue
            if n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == ended { self?.play() }
        }
    }

    func stop() {
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
        player.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    private func play() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: .mixWithOthers)
        try? session.setActive(true)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8000) else { return }
        buffer.frameLength = 8000 // zeroed: one second of silence
        engine.connect(player, to: engine.mainMixerNode, format: format)
        guard (try? engine.start()) != nil else { return }
        player.stop()
        player.scheduleBuffer(buffer, at: nil, options: .loops)
        player.play()
    }
}

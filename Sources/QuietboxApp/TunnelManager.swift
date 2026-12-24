import AVFoundation
import CoreLocation
import NetworkExtension
import QuietboxFFI
import QuietboxShared

/// What keeps the local proxy running in the background.
enum KeepAliveMethod: String, CaseIterable { case audio, location }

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

    @Published var keepAliveMethod: KeepAliveMethod {
        didSet {
            guard keepAliveMethod != oldValue else { return }
            UserDefaults.standard.set(keepAliveMethod.rawValue, forKey: "keepAlive")
            if keepAliveMethod == .location { locationDenied = false }
            if running && mode == .proxy {
                keepAlive(oldValue, on: false)
                keepAlive(keepAliveMethod, on: true)
            } else if keepAliveMethod == .location {
                location.authorize()
            }
        }
    }
    @Published private(set) var locationDenied = false

    private var manager: NETunnelProviderManager?
    private let audio = SilentAudio()
    private let location = BackgroundLocation()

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
        // 1080 was the old default and fails to bind on iOS
        port = UInt16(exactly: saved).flatMap { $0 >= 1024 && $0 != 1080 ? $0 : nil } ?? Shared.defaultPort
        keepAliveMethod = UserDefaults.standard.string(forKey: "keepAlive").flatMap(KeepAliveMethod.init) ?? .audio
        location.onDenied = { [weak self] in
            Task { @MainActor in
                // without permission nothing would keep the proxy running
                guard let self, self.keepAliveMethod == .location else { return }
                self.keepAliveMethod = .audio
                self.locationDenied = true
            }
        }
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
            keepAlive(keepAliveMethod, on: true)
        }
    }

    func stop() {
        if mode == .tunnel {
            manager?.connection.stopVPNTunnel()
        } else {
            qb_proxy_stop()
            keepAlive(keepAliveMethod, on: false)
            running = false
        }
    }

    private func keepAlive(_ method: KeepAliveMethod, on: Bool) {
        switch method {
        case .audio: on ? audio.start() : audio.stop()
        case .location: on ? location.start() : location.stop()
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
private final class SilentAudio {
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

/// The other way to stay awake: an app that gets location updates is not suspended. The locations are never read.
private final class BackgroundLocation: NSObject, CLLocationManagerDelegate {
    var onDenied: (() -> Void)?
    private let manager = CLLocationManager()
    private var active = false

    override init() {
        super.init()
        // Significant-change updates only wake an app. Since iOS 16.4 a distance filter, a low accuracy
        // or a hidden indicator lets iOS suspend it all the same.
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.delegate = self
    }

    func start() {
        active = true
        authorize()
    }

    func stop() {
        active = false
        manager.stopUpdatingLocation()
    }

    /// "When in use" is enough for updates that begin in the foreground. Asks only the first time.
    func authorize() {
        manager.requestWhenInUseAuthorization()
        update()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { update() }

    private func update() {
        switch manager.authorizationStatus {
        case .notDetermined: break
        case .authorizedAlways, .authorizedWhenInUse: if active { manager.startUpdatingLocation() }
        default: onDenied?()
        }
    }
}

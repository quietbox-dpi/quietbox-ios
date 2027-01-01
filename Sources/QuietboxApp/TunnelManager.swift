import AVFoundation
import CoreLocation
import Network
import NetworkExtension
import QuietboxFFI
import QuietboxShared
import UIKit
import WidgetKit

/// What keeps the local proxy running in the background.
enum KeepAliveMethod: String, CaseIterable { case audio, location }

/// Starts the system-wide tunnel if this build may have one, the local proxy otherwise.
@MainActor
final class TunnelManager: ObservableObject {
    enum Mode { case tunnel, proxy }

    static let shared = TunnelManager()

    @Published private(set) var mode: Mode
    @Published private(set) var running = false {
        didSet {
            // the tunnel extension says it itself, as it also runs without the app
            if mode == .proxy { Shared.isRunning = running }
            if #available(iOS 18, *) { ControlCenter.shared.reloadControls(ofKind: Shared.controlKind) }
        }
    }
    /// The system tunnel is on its way up; the local proxy starts at once.
    @Published private(set) var connecting = false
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
                keepAwake(by: keepAliveMethod)
            } else if keepAliveMethod == .location {
                location.authorize()
            }
        }
    }
    @Published private(set) var locationDenied = false

    private var manager: NETunnelProviderManager?
    private var awakeBy: KeepAliveMethod?
    private let audio = SilentAudio()
    private let location = BackgroundLocation()
    private let network = NWPathMonitor()
    private var interface: UInt32?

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
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.awakeBy != nil, self.awakeBy != self.keepAliveMethod else { return }
                self.keepAwake(by: self.keepAliveMethod)
            }
        }
        network.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in
                await self?.updateInterface()
                // the old network can keep its address for a moment
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                await self?.updateInterface()
            }
        }
        network.start(queue: .main)
        if mode == .tunnel {
            NotificationCenter.default.addObserver(forName: .NEVPNStatusDidChange, object: nil, queue: .main) { [weak self] n in
                guard let status = (n.object as? NEVPNConnection)?.status else { return }
                Task { @MainActor in self?.update(status) }
            }
            Task { await loadManager() }
        }
    }

    private func loadManager() async {
        manager = try? await NETunnelProviderManager.loadAllFromPreferences().first
        update(manager?.connection.status ?? .invalid)
    }

    private func update(_ status: NEVPNStatus) {
        connecting = status == .connecting || status == .reasserting
        running = status == .connected
    }

    /// For the Control Center item. Returns once the item can read the new state.
    func set(_ on: Bool) async throws {
        if mode == .tunnel { await loadManager() }
        // the setup and the VPN permission need the app on the screen
        guard UserDefaults.standard.bool(forKey: "hasCompletedOnboarding"), mode == .proxy || manager != nil else {
            throw NotSetUp()
        }
        guard Shared.isRunning != on else { return }
        if on { await start() } else { stop() }
        for _ in 0..<100 where Shared.isRunning != on && message == nil {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    /// Another app's VPN (Potatso) would send the proxy's own connections back to the proxy, so they are
    /// tied to Wi-Fi or mobile data.
    private func updateInterface() async {
        guard let name = Self.physicalInterface() else { return }
        let index = if_nametoindex(name)
        guard index != 0, index != interface else { return }
        interface = index
        qb_set_interface(name, index)
        if running && mode == .proxy { await start() }
    }

    /// Wi-Fi or Ethernet (en*) if it has a routable address, else mobile data. By name, because
    /// NWPathMonitor returns the VPN's utun even when told to leave VPNs out.
    private static func physicalInterface() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var names = Set<String>()
        for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let entry = entry?.pointee, let address = entry.ifa_addr,
                  Int32(entry.ifa_flags) & (IFF_UP | IFF_RUNNING) == IFF_UP | IFF_RUNNING,
                  [AF_INET, AF_INET6].contains(Int32(address.pointee.sa_family)) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let text = String(cString: host)
            if !text.hasPrefix("169.254.") && !text.hasPrefix("fe80:") { names.insert(String(cString: entry.ifa_name)) }
        }
        return names.filter { $0.hasPrefix("en") }.min() ?? (names.contains("pdp_ip0") ? "pdp_ip0" : nil)
    }

    func start() async {
        message = nil
        if mode == .tunnel, let id = Self.tunnelID {
            do {
                return try await startTunnel(id)
            } catch {
                mode = .proxy
                message = tr("Sistem tüneli başlatılamadı, yerel proxy kullanılıyor: \(error.localizedDescription)", "Could not start the system tunnel, using the local proxy: \(error.localizedDescription)", "Не удалось запустить системный туннель, используется локальный прокси: \(error.localizedDescription)")
            }
        }
        Shared.raiseFileLimit()
        if let failure = qbTake(qb_proxy_start(Shared.configPath, port, nil, nil)) {
            message = failure
            running = false
        } else {
            running = true
            // Location updates cannot begin in the background, where the Control Center item starts the app:
            // play audio until it is opened.
            keepAwake(by: UIApplication.shared.applicationState == .background ? awakeBy ?? .audio : keepAliveMethod)
        }
    }

    func stop() {
        if mode == .tunnel {
            manager?.connection.stopVPNTunnel()
        } else {
            qb_proxy_stop()
            keepAwake(by: nil)
            running = false
        }
    }

    private func keepAwake(by method: KeepAliveMethod?) {
        if let old = awakeBy, old != method { keepAlive(old, on: false) }
        awakeBy = method
        if let method { keepAlive(method, on: true) }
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

private struct NotSetUp: LocalizedError {
    var errorDescription: String? { tr("Önce quietbox'ı açıp başlatın", "Open quietbox and start it there first", "Сначала откройте quietbox и запустите его там") }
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

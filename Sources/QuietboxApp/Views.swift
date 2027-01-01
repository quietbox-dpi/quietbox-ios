import QuietboxFFI
import QuietboxShared
import SwiftUI

/// Title and content, scrollable. With `back` it has an app bar with an arrow instead of the large title.
private struct Screen<Content: View>: View {
    @Environment(\.palette) private var palette
    var title: String?
    var subtitle: String?
    var back: (() -> Void)?
    var width = Metrics.column
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            if let back, let title {
                HStack(spacing: 4) {
                    IconButton(symbol: .arrowBack, label: tr("Geri", "Back", "Назад"), ink: palette.onSurface, action: back)
                    Text(title).font(.titleLarge).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
                .frame(minHeight: 64)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if title != nil || subtitle != nil {
                        VStack(alignment: .leading, spacing: 8) {
                            if let title, back == nil {
                                Text(title).font(.headlineMedium).accessibilityAddTraits(.isHeader).padding(.top, 24)
                            }
                            if let subtitle {
                                Text(subtitle).font(.bodyMedium).foregroundColor(palette.onSurfaceVariant)
                            }
                        }
                        .appear()
                    }
                    content
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.bottom, 24)
                .frame(maxWidth: width, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .background(palette.surface.ignoresSafeArea())
        // the two-finger scrub of VoiceOver
        .accessibilityAction(.escape) { back?() }
    }
}

private struct Flags: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(.footnote, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Supporting: View {
    @Environment(\.palette) private var palette
    let text: String
    var ink: Color?

    var body: some View {
        Text(text).font(.bodyMedium).foregroundColor(ink ?? palette.onSurfaceVariant)
    }
}

// MARK: - Home

/// The button of the website (Hero.astro), a quarter larger, with its colours and timings. Its wavy outline spreads over
/// the screen when it turns on, hurries while connecting and falls back when it is turned off.
private struct PowerButton: View {
    enum Link { case off, connecting, on }

    private struct Phase {
        var link: Link
        var before: Link
        var since = Date.distantPast
        var angle = 0.0

        /// The outline turns while on, faster while connecting, and keeps its angle while off.
        func spin(at now: Date) -> Double {
            let speed: Double = link == .on ? 360 / 26 : link == .connecting ? 360 / 2.6 : 0
            return (angle + now.timeIntervalSince(since) * speed).truncatingRemainder(dividingBy: 360)
        }
    }

    private static let size: CGFloat = 215
    @Environment(\.palette) private var palette
    @Environment(\.animated) private var animated
    @Environment(\.visible) private var visible
    @State private var phase: Phase
    /// The waves of the last change are still on the screen.
    @State private var busy = false
    @State private var kicks = 0
    let link: Link
    let action: () -> Void

    init(link: Link, action: @escaping () -> Void) {
        self.link = link
        self.action = action
        _phase = State(initialValue: Phase(link: link, before: link))
    }

    var body: some View {
        Button(action: action) { EmptyView() }
            .buttonStyle(Style(link: link))
            .kick(kicks, .grow, stiffness: 320, damping: 0.32, velocity: 5)
            .frame(width: Self.size, height: Self.size)
            .background {
                // paused when nothing moves or nobody sees it
                TimelineView(.animation(paused: !animated || !visible || (link == .off && !busy))) { time in
                    let reach = Self.size * (busy ? 3.8 : 1.8)
                    Canvas { context, size in draw(in: context, size, at: time.date) }
                        .frame(width: reach, height: reach)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .overlay {
                if link == .connecting {
                    TimelineView(.animation(paused: !animated || !visible)) { time in
                        Circle()
                            .trim(from: 0, to: 0.25)
                            .stroke(palette.primary, style: StrokeStyle(lineWidth: Style.stroke, lineCap: .round))
                            .frame(width: Style.ring - Style.stroke, height: Style.ring - Style.stroke)
                            .rotationEffect(.degrees(phase.spin(at: time.date)))
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .accessibilityLabel(link == .off ? tr("Aç", "Turn on", "Включить") : tr("Kapat", "Turn off", "Выключить"))
            .onChange(of: link) { new in
                let now = Date()
                phase = Phase(link: new, before: phase.link, since: animated ? now : .distantPast, angle: phase.spin(at: now))
                busy = animated
                if new == .on {
                    kicks += 1
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } else if new == .off {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
            }
            .task(id: phase.since) {
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                if !Task.isCancelled { busy = false }
            }
    }

    private func draw(in context: GraphicsContext, _ size: CGSize, at now: Date) {
        let unit = Self.size / 200
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        let t = now.timeIntervalSince(phase.since), spin = phase.spin(at: now)
        func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
        func out(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
        func wave(_ color: Color, _ alpha: Double, scale: Double, turn: Double, width: CGFloat) {
            guard alpha > 0 else { return }
            let place = CGAffineTransform(translationX: middle.x, y: middle.y)
                .rotated(by: turn * .pi / 180)
                .scaledBy(x: unit * scale, y: unit * scale)
                .translatedBy(x: -100, y: -100)
            context.stroke(Self.halo.applying(place), with: .color(color.opacity(alpha)), lineWidth: width * unit)
        }

        if animated && phase.link == .on {
            let burst = clamp(t / 1.5)
            if burst < 1 {
                let glow = out(min(burst * 1.6, 1))
                let radius = Self.size * (0.4 + 1.5 * glow)
                context.fill(Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius)),
                             with: .radialGradient(Gradient(colors: [palette.primary.opacity(0.5 * (1 - glow)), palette.primary.opacity(0)]),
                                                   center: middle, startRadius: 0, endRadius: radius))
                for ring in 0..<3 {
                    // each starts a little after the one before it
                    let part = clamp((burst - Double(ring) * 0.14) / 0.72)
                    if part > 0 {
                        wave(palette.primary, 0.75 * (1 - part), scale: 0.9 + (3.6 - Double(ring) * 0.6) * out(part), turn: spin + 70 * out(part) + 20 * Double(ring), width: 5)
                    }
                }
            }
            // one quiet wave, then nothing for a while
            let echo = t.truncatingRemainder(dividingBy: 4.8) / 4.8 * 2.2
            if echo < 1 { wave(palette.primary, 0.3 * (1 - echo), scale: 1 + 0.75 * echo, turn: spin, width: 3) }
        }
        if animated && phase.before == .on && phase.link != .on && t < 0.62 {
            for ring in 0..<2 {
                let part = clamp((t / 0.62 - Double(ring) * 0.2) / 0.8)
                wave(palette.outline, 2.4 * part * (1 - part), scale: 2.1 - 1.4 * part * part * (3 - 2 * part), turn: spin - 60 * part, width: 4)
            }
        }
        let change = phase.link == .off ? 1 - clamp(t / 0.35) : phase.before == .off ? clamp(t / 0.35) : 1
        wave(palette.primary, 0.34 * change, scale: 1, turn: spin, width: 3)
        wave(palette.outline, 0.14 * (1 - change), scale: 1, turn: spin, width: 3)
    }

    /// The outline on a 200 grid, the same path as in the Android app.
    static let halo: Path = {
        let data = "M100 12 C112 12 119 20 130 23 C141 26 151 22 160 30 C169 38 167 49 173 59 C179 69 189 74 189 86 C189 98 181 106 181 118 C181 130 187 140 180 150 C173 160 162 160 153 168 C144 176 140 187 128 189 C116 191 107 183 95 184 C83 185 73 192 62 187 C51 182 49 171 40 163 C31 155 20 153 16 141 C12 129 19 120 17 108 C15 96 8 87 12 75 C16 63 27 60 34 50 C41 40 42 29 53 23 C64 17 74 22 85 18 C92 15 95 12 100 12 Z"
        let numbers = data.split { !$0.isNumber }.compactMap { Double($0) }
        let points = stride(from: 0, to: numbers.count, by: 2).map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) }
        var path = Path()
        path.move(to: points[0])
        for i in stride(from: 1, to: points.count, by: 3) { path.addCurve(to: points[i + 2], control1: points[i], control2: points[i + 1]) }
        path.closeSubpath()
        return path
    }()

    /// The ring and the core inside it; both get corners while pressed.
    private struct Style: ButtonStyle {
        static let ring: CGFloat = 165
        static let core: CGFloat = 127.5
        static let stroke: CGFloat = 4.375
        @Environment(\.palette) private var palette
        let link: Link

        func makeBody(configuration: Configuration) -> some View {
            let on = link == .on, pressed = configuration.isPressed
            let outline = RoundedRectangle(cornerRadius: Self.ring * (pressed ? 0.4 : 0.5), style: .circular)
            ZStack {
                outline.strokeBorder(on ? palette.primary : palette.outlineVariant, lineWidth: Self.stroke)
                RoundedRectangle(cornerRadius: Self.core * (pressed ? 0.36 : 0.5), style: .circular)
                    .fill(on ? palette.primary : palette.surfaceContainerHigh)
                    .overlay { Icon(symbol: .power, size: 42).foregroundColor(on ? palette.onPrimary : palette.onSurfaceVariant) }
                    .frame(width: Self.core, height: Self.core)
                    .animation(.timingCurve(0.05, 0.7, 0.1, 1, duration: 0.34), value: on)
                    .scaleEffect(on ? 1 : 0.93)
                    .animation(Motion.overshoot(0.42), value: on)
                    // it breathes while connecting
                    .scaleEffect(link == .connecting ? 1.09 : 1)
                    .animation(link == .connecting ? .easeInOut(duration: 0.62).repeatForever(autoreverses: true) : .easeOut(duration: 0.2), value: link)
                Ripple(pressed: pressed, ink: palette.onSurface).clipShape(outline)
            }
            .frame(width: Self.ring, height: Self.ring)
            .contentShape(outline)
            .scaleEffect(pressed ? 0.94 : 1)
            .animation(Motion.overshoot(0.34), value: pressed)
        }
    }
}

/// The splash screen of the Android app: the power icon and the outline draw themselves, then the app comes through them.
/// iOS cannot animate its own launch screen, so this covers the app right after it.
struct Splash: View {
    /// The app below starts to show.
    let leave: () -> Void
    let done: () -> Void
    @Environment(\.palette) private var palette
    @State private var drawn = false
    @State private var leaving = false

    var body: some View {
        ZStack {
            palette.surface
                .opacity(leaving ? 0 : 1)
                .animation(.easeInOut(duration: 0.26).delay(0.06), value: leaving)
            ZStack {
                // the outline is on a 200 grid, the icon on a 24 grid
                PowerButton.halo
                    .trim(from: 0, to: drawn ? 1 : 0)
                    .stroke(palette.onSurface.opacity(0.4), lineWidth: 3.4)
                    .animation(draw(0.44, after: 0.04), value: drawn)
                    .frame(width: 200, height: 200)
                    .rotationEffect(.degrees(drawn ? 0 : -90))
                    .animation(draw(0.5), value: drawn)
                    .scaleEffect(0.86)
                ZStack {
                    Self.arc.trim(from: 0, to: drawn ? 1 : 0).stroke(style: Self.pen).animation(draw(0.3), value: drawn)
                    Self.line.trim(from: 0, to: drawn ? 1 : 0).stroke(style: Self.pen)
                        // a round end shows even at zero length
                        .opacity(drawn ? 1 : 0)
                        .animation(draw(0.16, after: 0.22), value: drawn)
                }
                .foregroundColor(palette.onSurface)
                .frame(width: 72, height: 72)
            }
            .scaleEffect(leaving ? 2.4 : 1)
            .opacity(leaving ? 0 : 1)
            .animation(.easeInOut(duration: 0.32), value: leaving)
        }
        .ignoresSafeArea()
        .allowsHitTesting(!leaving)
        .accessibilityHidden(true)
        .task {
            drawn = true
            try? await Task.sleep(nanoseconds: 600_000_000)
            leaving = true
            leave()
            try? await Task.sleep(nanoseconds: 350_000_000)
            done()
        }
    }

    private func draw(_ duration: Double, after delay: Double = 0) -> Animation {
        .timingCurve(0.4, 0, 0.2, 1, duration: duration).delay(delay)
    }

    private static let pen = StrokeStyle(lineWidth: 6.6, lineCap: .round)
    private static let line = Path { path in
        path.move(to: CGPoint(x: 36, y: 9))
        path.addLine(to: CGPoint(x: 36, y: 36))
    }
    private static let arc = Path { path in
        path.addRelativeArc(center: CGPoint(x: 36, y: 38.64), radius: 24, startAngle: .degrees(229.5), delta: .degrees(-279))
    }
}

struct HomeView: View {
    let openTab: (Int) -> Void
    let open: (Page) -> Void
    @Environment(\.palette) private var palette
    @EnvironmentObject var store: Store
    @EnvironmentObject var tunnel: TunnelManager
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        // regular width: iPhone Duo's inner display and iPad; one column each side of the fold
        if sizeClass == .regular {
            Screen(width: .infinity) {
                HStack(spacing: 48) {
                    status.frame(maxWidth: .infinity)
                    details.frame(maxWidth: .infinity)
                }
                .padding(.top, 96)
            }
        } else {
            Screen {
                status.frame(maxWidth: .infinity).padding(.top, 32)
                details
            }
        }
    }

    private var link: PowerButton.Link { tunnel.running ? .on : tunnel.connecting ? .connecting : .off }

    private var status: some View {
        VStack(spacing: 12) {
            PowerButton(link: link) {
                if link == .off { Task { await tunnel.start() } } else { tunnel.stop() }
            }
            .appear()
            VStack(spacing: 4) {
                // what comes when it turns on rises, what comes when it turns off falls
                ZStack {
                    VStack(spacing: 4) {
                        Text(title).font(.headlineMedium)
                        Supporting(text: detail)
                    }
                    .id(link)
                    .transition(.opacity.combined(with: .offset(y: link == .off ? -32 : 32)))
                }
                .animation(Motion.overshoot(0.38), value: link)
                if let message = tunnel.message {
                    Supporting(text: message, ink: palette.error)
                }
            }
            .multilineTextAlignment(.center)
            .appear()
        }
    }

    private var title: String {
        switch link {
        case .off: return tr("Kapalı", "Off", "Выключено")
        case .connecting: return tr("Bağlanıyor", "Connecting", "Подключение")
        case .on: return tr("Aktif", "On", "Включено")
        }
    }

    private var detail: String {
        switch link {
        case .off: return tr("Açmak için düğmeye basın", "Press the button to turn it on", "Нажмите кнопку, чтобы включить")
        case .connecting: return tr("Sistem tüneli başlatılıyor", "Starting the system tunnel", "Запуск системного туннеля")
        case .on:
            return tunnel.mode == .tunnel ? tr("Sistem tüneli çalışıyor", "The system tunnel is running", "Системный туннель работает")
                : tr("Uygulamayı kapatırsanız proxy durur", "Closing the app stops the proxy", "Если закрыть приложение, прокси остановится")
        }
    }

    @ViewBuilder private var details: some View {
        if let c = store.config {
            TileList {
                if let profile = c.profiles.first(where: { $0.name == c.active }) {
                    link(tr("Strateji", "Strategy", "Стратегия"), shownProfile(profile.name), .tune) { openTab(2) }
                } else {
                    link(tr("Kurulumu başlat", "Start setup", "Начать настройку"), tr("Bağlantınızda işe yarayan stratejiyi bulur", "Finds the strategy that works on your connection", "Находит стратегию, которая работает на вашем подключении"), .setup) { open(.setup) }
                }
                let server = store.servers.first { $0.spec == c.dns_server }
                link(tr("DNS sunucusu", "DNS server", "DNS-сервер"), server.map { "\($0.name) · \($0.protocol)" } ?? c.dns_server, .dns) { openTab(1) }
                if tunnel.mode == .proxy {
                    link(tr("Uygulamaları bağla", "Connect apps", "Подключить приложения"), tr("Potatso veya Wi-Fi ayarlarıyla", "With Potatso or the Wi-Fi settings", "Через Potatso или настройки Wi-Fi"), .link) { open(.connect) }
                }
            }
        }
    }

    private func link(_ title: String, _ supporting: String, _ icon: Symbol, action: @escaping () -> Void) -> some View {
        Tile {
            Row(title, supporting: supporting, action: action) { Icon(symbol: icon) } trailing: { Icon(symbol: .chevronRight) }
        }
    }
}

/// How to send traffic to the local proxy.
struct ConnectView: View {
    let back: () -> Void
    @Environment(\.palette) private var palette
    @EnvironmentObject var tunnel: TunnelManager

    /// A Clash configuration, which Potatso imports as pasted text: everything goes to the local proxy.
    private var yaml: String {
        """
        mode: rule
        proxies:
          - name: quietbox
            type: socks5
            server: 127.0.0.1
            port: \(tunnel.port)
            udp: true
        proxy-groups:
          - name: Proxy
            type: select
            proxies:
              - quietbox
        rules:
          - MATCH,Proxy

        """
    }

    var body: some View {
        Screen(title: tr("Uygulamaları bağla", "Connect apps", "Подключить приложения"), subtitle: tr("quietbox yalnızca kendisine yönlendirilen trafiği açar. Aşağıdaki yollardan birini seçin.", "quietbox only unblocks traffic that is sent to it. Pick one of the ways below.", "quietbox обрабатывает только направленный в него трафик. Выберите один из способов ниже."), back: back) {
            TileList(title: "Potatso") {
                Tile {
                    VStack(alignment: .leading, spacing: 16) {
                        step(1, tr("Yapılandırmayı kopyalayın.", "Copy the configuration.", "Скопируйте конфигурацию."))
                        CopyButton(title: tr("Potatso YAML'ını kopyala", "Copy the Potatso YAML", "Скопировать YAML для Potatso"), text: yaml, kind: .filled).padding(.leading, 40)
                        step(2, tr("Potatso'da Ana Sayfa › … › Bağlantı/Dosya ile İçe Aktar'ı açın.", "In Potatso, open Home › … › Import via Link/File.", "В Potatso на главном экране откройте … › Import via Link/File."))
                        step(3, tr("Metni Bağlantı alanına yapıştırıp Devam'a dokunun ve içe aktarın.", "Paste the text into the link field, continue and import it.", "Вставьте текст в поле ссылки, продолжите и импортируйте."))
                        step(4, tr("Çıkış Modu Kural olsun, sonra Potatso'yu açın.", "Set the outbound mode to Rule, then turn Potatso on.", "Выберите режим по правилам (Rule), затем включите Potatso."))
                    }
                    .padding(16)
                }
                Tile {
                    Row(tr("Kill Switch kapalı olmalı", "Kill Switch must be off", "Kill Switch должен быть выключен"), supporting: tr("Açıksa bağlantı döngüye girer ve internet kesilir.", "If it is on, the connection loops and the internet stops working.", "Иначе соединение зациклится и интернет пропадёт."), leading: { Icon(symbol: .info) })
                }
            }
            TileList(title: "Wi-Fi") {
                Tile {
                    Row("HTTP Proxy", supporting: tr("iOS Ayarlar › Wi-Fi › ağınız › HTTP Proxy › Elle\nSunucu 127.0.0.1, port \(tunnel.port.description). Mobil veriyi kapsamaz.", "iOS Settings › Wi-Fi › your network › HTTP Proxy › Manual\nServer 127.0.0.1, port \(tunnel.port.description). Does not cover mobile data.", "Настройки iOS › Wi-Fi › ваша сеть › Прокси HTTP › Вручную\nСервер 127.0.0.1, порт \(tunnel.port.description). Не действует для мобильных данных."))
                }
            }
            TileList(title: tr("Diğer uygulamalar", "Other apps", "Другие приложения")) {
                Tile {
                    Row("SOCKS5 / HTTP", supporting: "127.0.0.1:\(tunnel.port.description)")
                    CopyButton(title: tr("Adresi kopyala", "Copy the address", "Скопировать адрес"), text: "socks5://127.0.0.1:\(tunnel.port)")
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                }
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(String(number))
                .font(.labelMedium)
                .foregroundColor(palette.onSecondaryContainer)
                .frame(width: 24, height: 24)
                .background(palette.secondaryContainer, in: Circle())
            Text(text).font(.bodyMedium).padding(.top, 3)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - DNS

/// Counts up to a new value.
private struct Latency: View, Animatable {
    var ms: Double
    /// Shown in its place.
    let note: String?

    var animatableData: Double {
        get { ms }
        set { ms = newValue }
    }

    var body: some View { Text(note ?? "\(Int(ms.rounded())) ms") }
}

struct DNSView: View {
    @Environment(\.palette) private var palette
    @EnvironmentObject var store: Store

    /// One per name, with a server for each protocol. After a test the fastest comes first.
    private var providers: [(name: String, servers: [DNSServer])] {
        let list: [(name: String, servers: [DNSServer])] = store.servers.reduce(into: []) { list, s in
            if let i = list.firstIndex(where: { $0.name == s.name }) { list[i].servers.append(s) } else { list.append((s.name, [s])) }
        }
        guard store.servers.contains(where: \.measured) else { return list }
        return list.enumerated()
            .sorted { (rank(shown($0.element.servers)), $0.offset) < (rank(shown($1.element.servers)), $1.offset) }
            .map(\.element)
    }

    /// The one in use, else the fastest that can be trusted; before a test, the first.
    private func shown(_ servers: [DNSServer]) -> DNSServer {
        servers.first { $0.spec == store.config?.dns_server } ?? servers.min { rank($0) < rank($1) }!
    }

    var body: some View {
        Screen(title: "DNS", subtitle: tr("Şifreli DNS'e (DoH, DoT) yolda müdahale edilemez, düz DNS'e ise sıkça edilir.", "Encrypted DNS (DoH, DoT) cannot be tampered with on the way; plain DNS often is.", "Шифрованный DNS (DoH, DoT) нельзя подменить по пути, а обычный DNS подменяют часто.")) {
            MaterialButton(title: store.measuring ? tr("Ölçülüyor…", "Measuring…", "Измерение…") : tr("Hız testi yap", "Run speed test", "Проверить скорость"), kind: .filled, large: true, busy: store.measuring) { store.loadServers(measure: true) }
                .disabled(store.measuring)
                .appear()
            let providers = self.providers
            TileList {
                ForEach(providers, id: \.name) { provider($0.name, $0.servers) }
            }
            .animation(Motion.spatial, value: providers.map(\.name))
            TileList(title: tr("Özel sunucu", "Custom server", "Свой сервер")) {
                Tile {
                    EntryRow(label: tr("Adres", "Address", "Адрес"), placeholder: tr("https://…, tls://… veya IP", "https://…, tls://… or IP", "https://…, tls://… или IP")) { spec in
                        let saved = store.edit { if !$0.dns_custom.contains(spec) { $0.dns_custom.append(spec) } }
                        if saved { store.loadServers() }
                        return saved
                    }
                    .padding(16)
                }
            }
        }
    }

    private func provider(_ name: String, _ servers: [DNSServer]) -> some View {
        let current = store.config?.dns_server
        let server = shown(servers)
        let selected = server.spec == current
        let badge = server.poisoned ? Badge(text: tr("Müdahale var", "Tampered", "Подмена"), ink: palette.onErrorContainer, fill: palette.errorContainer)
            : servers.contains(where: \.best) ? Badge(text: tr("En iyi", "Best", "Лучший"), ink: palette.onTertiaryContainer, fill: palette.tertiaryContainer, turn: 40) : nil
        return Tile(selected: selected) {
            Row(name, supporting: detail(servers), badge: badge, action: {
                if !selected { use(server.spec) }
            }) {
                RadioMark(selected: selected)
            } trailing: {
                latency(server)
            }
            .accessibilityAddTraits(selected ? .isSelected : [])
            if servers.count > 1 {
                Segments(options: servers.map { .init(id: $0.spec, title: $0.protocol, failed: $0.poisoned || $0.measured && $0.ms == nil) },
                         selected: current ?? "", select: use)
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    .padding(.bottom, 12)
            }
        }
    }

    /// The time and, as a bar, how it compares to the slowest.
    private func latency(_ s: DNSServer) -> some View {
        let failed = s.measured && s.ms == nil
        let slowest = max(store.servers.compactMap(\.ms).max() ?? 1, 1)
        let part = CGFloat(s.ms ?? 0) / CGFloat(slowest)
        return VStack(alignment: .trailing, spacing: 6) {
            Latency(ms: Double(s.ms ?? 0), note: failed ? tr("Yanıt yok", "No answer", "Нет ответа") : s.ms == nil ? "–" : nil)
                .font(.bodyMedium)
                .foregroundColor(failed ? palette.error : nil)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Capsule(style: .circular)
                .fill(palette.surfaceContainerHighest)
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    Capsule(style: .circular).fill(s.poisoned ? palette.error : palette.primary).frame(width: 72 * part)
                }
        }
        .frame(width: 72)
        .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.9), value: s.ms)
    }

    private func use(_ spec: String) {
        withAnimation(Motion.spatial) { _ = store.edit { $0.dns_server = spec } }
    }

    private func rank(_ s: DNSServer) -> Int { s.poisoned || s.ms == nil ? .max : s.ms! }

    private func detail(_ servers: [DNSServer]) -> String? {
        // the buttons below name the protocols already
        if servers.count > 1 && !servers.contains(where: \.measured) { return nil }
        return servers.map { s in
            if s.poisoned { return tr("\(s.protocol) müdahale var", "\(s.protocol) tampered", "\(s.protocol) подмена") }
            if !s.measured { return s.protocol }
            return "\(s.protocol) " + (s.ms.map { "\($0) ms" } ?? tr("yanıt yok", "no answer", "нет ответа"))
        }.joined(separator: " · ")
    }
}

// MARK: - Strategies

struct StrategiesView: View {
    @Environment(\.palette) private var palette
    @EnvironmentObject var store: Store
    @State private var expanded: String?
    @State private var adding = false
    @State private var name = ""
    @State private var strategy = ""

    var body: some View {
        Screen(title: tr("Stratejiler", "Strategies", "Стратегии"), subtitle: tr("Etkin profil, stratejisini tüm sitelere veya yalnızca kendi alan adlarına uygular.", "The active profile applies its strategy to all sites, or only to its own domains.", "Активный профиль применяет свою стратегию ко всем сайтам или только к своим доменам.")) {
            if let profiles = store.config?.profiles, !profiles.isEmpty {
                TileList {
                    ForEach(profiles, id: \.name) { profile($0).transition(.opacity) }
                }
                .animation(Motion.spatial, value: profiles.map(\.name))
            } else {
                Supporting(text: tr("Henüz profil yok. Kurulum sizin için bir tane oluşturur, isterseniz kendiniz de ekleyebilirsiniz.", "No profiles yet. Setup makes one for you, or you can add your own.", "Профилей пока нет. Настройка создаст профиль за вас, либо добавьте свой."))
            }
            if adding {
                TileList(title: tr("Yeni profil", "New profile", "Новый профиль")) {
                    Tile {
                        VStack(alignment: .trailing, spacing: 12) {
                            OutlinedField(label: tr("Profil adı", "Profile name", "Имя профиля"), placeholder: tr("Örn. Ev", "E.g. Home", "Напр. Дом"), text: $name)
                            OutlinedField(label: tr("Strateji bayrakları", "Strategy flags", "Флаги стратегии"), placeholder: "--split-pos=1,midsld", text: $strategy)
                            HStack(spacing: 8) {
                                MaterialButton(title: tr("Vazgeç", "Cancel", "Отмена"), kind: .text) { setAdding(false) }
                                MaterialButton(title: tr("Kaydet", "Save", "Сохранить"), kind: .filled, action: add).disabled(name.isEmpty || strategy.isEmpty)
                            }
                        }
                        .padding(16)
                    }
                }
                .transition(.opacity)
            } else {
                MaterialButton(title: tr("Yeni profil", "New profile", "Новый профиль"), icon: .add) { setAdding(true) }.appear()
            }
        }
    }

    private func profile(_ p: Config.Profile) -> some View {
        let active = store.config?.active == p.name
        let open = expanded == p.name
        return VStack(spacing: 2) {
            Tile(selected: active) {
                HStack(spacing: 0) {
                    Row(shownProfile(p.name), supporting: p.domains.isEmpty ? tr("Tüm siteler", "All sites", "Все сайты") : tr("\(p.domains.count) alan adı", "Domains: \(p.domains.count)", "Домены: \(p.domains.count)"),
                        action: { if !active { store.edit { $0.active = p.name } } },
                        leading: { RadioMark(selected: active) })
                    .accessibilityAddTraits(active ? .isSelected : [])
                    Button { withAnimation(Motion.spatial) { expanded = open ? nil : p.name } } label: {
                        ExpandArrow(expanded: open).frame(width: 48, height: 48)
                    }
                    .buttonStyle(PressStyle(ink: palette.onSurface, shape: Circle()))
                    .accessibilityLabel(tr("Teknik detaylar: \(shownProfile(p.name))", "Technical details: \(shownProfile(p.name))", "Технические подробности: \(shownProfile(p.name))"))
                    .accessibilityValue(open ? tr("Açık", "Open", "Открыто") : tr("Kapalı", "Closed", "Закрыто"))
                    .padding(.trailing, 4)
                }
            }
            if open {
                Tile {
                    VStack(alignment: .leading, spacing: 4) {
                        Flags(text: p.strategy)
                        MaterialButton(title: tr("Sil", "Delete", "Удалить"), icon: .delete, kind: .error) { store.delete(profile: p.name) }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .padding(EdgeInsets(top: 16, leading: 16, bottom: 4, trailing: 8))
                }
                .transition(.opacity)
            }
        }
    }

    private func setAdding(_ on: Bool) {
        withAnimation(Motion.spatial) { adding = on }
    }

    private func add() {
        let stored = storedProfile(name.trimmingCharacters(in: .whitespaces))
        if store.config?.profiles.contains(where: { $0.name == stored }) == true {
            store.notice = Notice(text: tr("\"\(shownProfile(stored))\" adlı bir profil zaten var.", "There is already a profile named \"\(shownProfile(stored))\".", "Профиль «\(shownProfile(stored))» уже существует."))
            return
        }
        let saved = store.edit { c in
            c.profiles.append(.init(name: stored, strategy: strategy, domains: []))
            if !c.profiles.contains(where: { $0.name == c.active }) { c.active = stored }
        }
        if saved {
            name = ""
            strategy = ""
            setAdding(false)
        }
    }
}

// MARK: - Settings

private extension KeepAliveMethod {
    var title: String {
        switch self {
        case .audio: return tr("Sessiz ses", "Silent audio", "Беззвучное аудио")
        case .location: return tr("Konum", "Location", "Геолокация")
        }
    }

    var detail: String {
        switch self {
        case .audio: return tr("Duyulmayan bir ses çalar. Aramalar ve ses kullanan bazı uygulamalar bunu kesebilir.", "Plays a sound you cannot hear. Calls and some apps that use audio can interrupt it.", "Воспроизводит неслышный звук. Звонки и некоторые приложения со звуком могут его прервать.")
        case .location: return tr("Sese dokunmaz ama daha çok pil harcar. Konum izni ister ve iOS konum göstergesini açar. Konumunuz kaydedilmez.", "Leaves audio alone but uses more battery. Asks for location access and shows the iOS location indicator. Your location is not stored.", "Не затрагивает звук, но расходует больше заряда. Запрашивает доступ к геолокации и включает индикатор iOS. Ваше местоположение не сохраняется.")
        }
    }
}

struct SettingsView: View {
    let open: (Page) -> Void
    let checkNow: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.animated) private var animated
    @AppStorage("animations") private var animations = true
    @AppStorage("checkUpdates") private var checkUpdates = true
    @EnvironmentObject var store: Store
    @EnvironmentObject var tunnel: TunnelManager

    var body: some View {
        Screen(title: tr("Ayarlar", "Settings", "Настройки"), subtitle: tr("Değişiklikler hemen kaydedilir.", "Changes are saved immediately.", "Изменения сохраняются сразу.")) {
            TileList(title: tr("Bağlantı", "Connection", "Подключение")) {
                Tile {
                    Row(tr("Kurulum", "Setup", "Настройка"), supporting: tr("Bağlantıyı yeniden test eder, DNS sunucusunu ve stratejiyi seçer", "Tests the connection again and picks the DNS server and the strategy", "Заново проверяет подключение и выбирает DNS-сервер и стратегию"), action: { open(.setup) }) {
                        Icon(symbol: .setup)
                    } trailing: {
                        Icon(symbol: .chevronRight)
                    }
                }
                ExpandingTile(title: tr("Proxy portu", "Proxy port", "Порт прокси"), supporting: String(tunnel.port), icon: .lan) {
                    Supporting(text: tr("1024–65535 arasında bir sayı girin. Proxy'yi kullanan uygulamalarda da güncelleyin.", "Enter a number from 1024 to 65535. Update it in the apps that use the proxy too.", "Введите число от 1024 до 65535. Измените его и в приложениях, которые используют прокси."))
                    EntryRow(label: tr("Port", "Port", "Порт"), placeholder: String(tunnel.port), button: tr("Uygula", "Apply", "Применить"), valid: { UInt16($0) ?? 0 >= 1024 }) { text in
                        guard let port = UInt16(text) else { return false }
                        tunnel.port = port
                        Task { await tunnel.restart() }
                        return true
                    }
                    .keyboardType(.numberPad)
                }
                if tunnel.mode == .proxy && tunnel.running {
                    ExpandingTile(title: tr("Bağlantı günlüğü", "Connection log", "Журнал подключений"), icon: .log) {
                        TimelineView(.periodic(from: .now, by: 2)) { _ in Flags(text: qbTake(qb_proxy_log()) ?? "") }
                    }
                }
            }
            if tunnel.mode == .proxy { background }
            appearance
            TileList(title: tr("Hakkında", "About", "О приложении")) {
                Tile {
                    Row("quietbox \(Latest.installed)", supporting: tunnel.mode == .tunnel ? tr("Sistem tüneli", "System tunnel", "Системный туннель") : tr("Yerel SOCKS5 / HTTP proxy", "Local SOCKS5 / HTTP proxy", "Локальный прокси SOCKS5 / HTTP"),
                        leading: { Icon(symbol: .info) })
                }
                Tile {
                    HStack(spacing: 0) {
                        let title = tr("Güncellemeleri denetle", "Check for updates", "Проверять обновления")
                        Row(title, supporting: tr("Günde bir kez web sitesine bakar.", "Looks at the website once a day.", "Раз в день обращается к сайту."))
                        Switch(label: title, isOn: checkUpdates) { checkUpdates.toggle() }.padding(.trailing, 16)
                    }
                }
                Tile {
                    Row(tr("Şimdi denetle", "Check now", "Проверить сейчас"), supporting: tr("Yeni sürüm olup olmadığına hemen bakar.", "Looks for a new version right away.", "Сразу проверяет, есть ли новая версия."), action: checkNow)
                }
            }
        }
    }

    private var background: some View {
        TileList(title: tr("Arka planda çalışma", "Running in the background", "Работа в фоне")) {
            ForEach(KeepAliveMethod.allCases, id: \.self) { method in
                let selected = tunnel.keepAliveMethod == method
                Tile(selected: selected) {
                    Row(method.title, supporting: method.detail, action: { tunnel.keepAliveMethod = method }, leading: { RadioMark(selected: selected) })
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            if tunnel.locationDenied {
                Tile {
                    Supporting(text: tr("Konum izni yok, sessiz ses kullanılıyor. İzni iOS Ayarlar › Gizlilik › Konum Servisleri bölümünden verebilirsiniz.", "No location access, using silent audio. You can allow it in iOS Settings › Privacy › Location Services.", "Нет доступа к геолокации, используется беззвучное аудио. Разрешить можно в Настройки iOS › Конфиденциальность › Службы геолокации."), ink: palette.error)
                        .padding(16)
                }
            }
        }
    }

    private var appearance: some View {
        let current = store.config.flatMap { Accent.parse($0.accent) } ?? Accent.fallback
        return TileList(title: tr("Görünüm", "Appearance", "Внешний вид")) {
            Tile {
                Segments(options: [.init(id: "system", title: tr("Sistem", "System", "Система")), .init(id: "dark", title: tr("Koyu", "Dark", "Тёмная")), .init(id: "light", title: tr("Açık", "Light", "Светлая"))],
                         selected: store.config?.theme ?? "dark") { theme in _ = reveal(animated: animated) { store.edit { $0.theme = theme } } }
                    .padding(12)
            }
            Tile {
                HStack(spacing: 0) {
                    ForEach(Accent.presets, id: \.rgb) { swatch($0.rgb, tr($0.tr, $0.en, $0.ru), selected: $0.rgb == current) }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 12)
            }
            ExpandingTile(title: tr("Özel renk", "Custom colour", "Свой цвет"), supporting: Accent.hex(current), icon: .palette) {
                EntryRow(label: tr("Renk kodu", "Colour code", "Код цвета"), placeholder: Accent.hex(current), button: tr("Uygula", "Apply", "Применить"), valid: { Accent.parse($0) != nil }) {
                    Accent.parse($0).map(setAccent) ?? false
                }
            }
            Tile {
                HStack(spacing: 0) {
                    let title = tr("Animasyonlar", "Animations", "Анимация")
                    Row(title, supporting: tr("Uygulamadaki bütün hareketler. Kapalıyken daha sakindir ve biraz pil kazandırır.", "Movement in the whole app. Off is calmer and saves a little battery.", "Все движения в приложении. Без них спокойнее и немного экономится заряд."))
                    Switch(label: title, isOn: animations) { animations.toggle() }.padding(.trailing, 16)
                }
            }
        }
    }

    /// The selected colour turns from a circle into the wavy shape.
    private func swatch(_ rgb: UInt32, _ name: String, selected: Bool) -> some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            _ = setAccent(rgb)
        } label: {
            Cookie(depth: selected ? 0.12 : 0)
                .fill(Color(hex: rgb))
                .rotationEffect(.degrees(selected ? 120 : 0))
                .frame(width: 42, height: 42)
                .overlay { if selected { Icon(symbol: .check).foregroundColor(.black).popIn(turn: 120) } }
                .frame(maxWidth: .infinity, minHeight: 48)
                .animation(.spring(response: 0.36, dampingFraction: 0.5), value: selected)
        }
        .buttonStyle(PressStyle(ink: palette.onSurface, shape: Circle()))
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func setAccent(_ rgb: UInt32) -> Bool {
        reveal(animated: animated) { store.edit { $0.accent = Accent.hex(rgb) } }
    }
}

// MARK: - Setup

struct SetupView: View {
    /// The first run: there is nothing to go back to.
    let welcome: Bool
    let leave: () -> Void
    let start: () -> Void
    @Environment(\.palette) private var palette
    @EnvironmentObject var store: Store
    @State private var expanded: String?
    @State private var details = false

    var body: some View {
        Screen(title: welcome ? tr("quietbox'a hoş geldiniz", "Welcome to quietbox", "Добро пожаловать в quietbox") : tr("Kurulum", "Setup", "Настройка"),
               subtitle: tr("Bağlantınızda nelerin engellendiğini ve bunların nasıl açılacağını bulur. Başlamadan önce diğer VPN'leri kapatın ve bitene kadar uygulamada kalın.", "Finds out what is blocked on your connection and how to unblock it. Turn off other VPNs before you start, and stay in the app until it is done.", "Определяет, что заблокировано на вашем подключении и как это открыть. Перед началом отключите другие VPN и не выходите из приложения до завершения."),
               back: welcome || store.scanning ? nil : leave) {
            TileList {
                step(.dns, tr("DNS sunucularını karşılaştır", "Compare DNS servers", "Сравнить DNS-серверы"))
                step(.sites, tr("Siteleri kontrol et", "Check the sites", "Проверить сайты"))
                step(.strategies, tr("Strateji bul", "Find a strategy", "Найти стратегию"))
            }
            actions
            if store.phase == .done, let result = store.result {
                VStack(alignment: .leading, spacing: 10) {
                    Text(tr("Kurulum tamamlandı", "Setup is done", "Настройка завершена")).font(.titleLargeEmphasized)
                    Text(result.text).font(.bodyMedium)
                    if let strategy = result.strategy {
                        Button { withAnimation(Motion.spatial) { details.toggle() } } label: {
                            HStack {
                                Text(tr("Teknik detaylar", "Technical details", "Технические подробности")).font(.labelLarge)
                                Spacer(minLength: 8)
                                ExpandArrow(expanded: details)
                            }
                            .frame(minHeight: 48)
                        }
                        .buttonStyle(PressStyle(ink: palette.onPrimaryContainer, shape: RoundedRectangle(cornerRadius: 8, style: .circular)))
                        .accessibilityValue(details ? tr("Açık", "Open", "Открыто") : tr("Kapalı", "Closed", "Закрыто"))
                        if details { Flags(text: strategy).transition(.opacity) }
                    }
                }
                .foregroundColor(palette.onPrimaryContainer)
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.primaryContainer, in: RoundedRectangle(cornerRadius: 28, style: .circular))
                // its text is already gone when a new test starts
                .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.7)).animation(Motion.overshoot(0.46)), removal: .identity))
            }
            TileList(title: tr("Test edilecek siteler", "Sites to test", "Сайты для проверки")) {
                if !store.scanning {
                    Tile {
                        EntryRow(label: tr("Eklenecek site", "Site to add", "Добавить сайт"), placeholder: tr("ornek.com", "example.com", "example.com")) { store.add(site: $0) }
                            .keyboardType(.URL)
                            .padding(16)
                    }
                    .transition(.opacity)
                }
                ForEach(Array((store.config?.categories ?? []).enumerated()), id: \.element.name) { category($0.offset, $0.element) }
            }
        }
        .animation(Motion.spatial, value: store.phase)
    }

    private var actions: some View {
        VStack(spacing: 8) {
            switch store.phase {
            case .idle:
                MaterialButton(title: tr("Başlat", "Start", "Начать"), kind: .filled, large: true) { store.scan() }
                if welcome { MaterialButton(title: tr("Şimdilik atla", "Skip for now", "Пропустить"), kind: .text, large: true, action: leave) }
            case .done:
                MaterialButton(title: tr("quietbox'ı aç", "Start quietbox", "Запустить quietbox"), kind: .filled, large: true, action: start)
                MaterialButton(title: tr("Tekrar çalıştır", "Run again", "Повторить"), large: true) { store.scan() }
            default:
                MaterialButton(title: tr("Vazgeç", "Cancel", "Отмена"), large: true) { store.cancelScan() }
            }
        }
        .appear()
    }

    private func step(_ phase: SetupPhase, _ text: String) -> some View {
        let done = store.phase.rawValue > phase.rawValue
        let now = store.phase == phase
        return Tile {
            HStack(spacing: 16) {
                ZStack {
                    if now {
                        Spinner().popIn()
                    } else if done {
                        Cookie().fill(palette.primary)
                            .overlay { Icon(symbol: .check, size: 20).foregroundColor(palette.onPrimary) }
                            .popIn(turn: 180)
                    } else {
                        Circle().fill(palette.surfaceContainerHighest)
                            .overlay { Text(String(phase.rawValue)).font(.labelLarge).dynamicTypeSize(...DynamicTypeSize.xxLarge) }
                    }
                }
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(text).font(now ? .titleMedium : .bodyLarge)
                        .accessibilityLabel(text + (done ? tr(", tamamlandı", ", done", ", готово") : now ? tr(", sürüyor", ", in progress", ", выполняется") : tr(", bekliyor", ", waiting", ", ожидает")))
                    if now && phase == .strategies {
                        LinearProgress(value: store.progress)
                        Text(store.trying).font(.bodySmall).foregroundColor(palette.onSurfaceVariant)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private func category(_ index: Int, _ c: Config.Category) -> some View {
        let title = shownCategory(c.name)
        let open = expanded == c.name
        let active = c.enabled ? c.probes.filter(\.enabled).count : 0
        return VStack(spacing: 2) {
            Tile {
                HStack(spacing: 0) {
                    Row(title, supporting: tr("\(active) / \(c.probes.count) site", "Sites: \(active) / \(c.probes.count)", "Сайты: \(active) / \(c.probes.count)"), action: {
                        withAnimation(Motion.spatial) { expanded = open ? nil : c.name }
                    }, leading: { ExpandArrow(expanded: open) })
                    .accessibilityValue(open ? tr("Açık", "Open", "Открыто") : tr("Kapalı", "Closed", "Закрыто"))
                    // nothing can be changed during the test
                    if !store.scanning {
                        Switch(label: title, isOn: c.enabled) { store.toggle(category: index) }
                            .padding(.trailing, 16)
                            .transition(.opacity)
                    }
                }
            }
            if open {
                Tile {
                    VStack(spacing: 0) {
                        if c.probes.isEmpty {
                            Supporting(text: tr("Eklediğiniz siteler burada görünür.", "Sites you add appear here.", "Здесь появятся добавленные вами сайты.")).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        }
                        ForEach(c.probes, id: \.domain) { site($0, in: c, index).transition(.opacity) }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .animation(Motion.spatial, value: c.probes.map(\.domain))
                }
                .transition(.opacity)
            }
        }
    }

    private func site(_ p: Config.Probe, in c: Config.Category, _ index: Int) -> some View {
        HStack(spacing: 8) {
            Text(p.domain)
                .font(.bodyMedium)
                .foregroundColor(c.enabled && p.enabled ? palette.onSurface : palette.onSurfaceVariant)
                .lineLimit(1)
                .truncationMode(.middle)
                // as high as the switch, which is not always there
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            if c.enabled && p.enabled, let state = store.sites[p.domain] {
                Badge(text: shownState(state), ink: state == "ok" ? nil : state == "blocked" ? palette.error : palette.warn)
            }
            if c.name == "Custom sites" && !store.scanning {
                IconButton(symbol: .close, label: tr("Kaldır: \(p.domain)", "Remove: \(p.domain)", "Удалить: \(p.domain)")) { store.remove(site: p.domain) }
            }
            if !store.scanning {
                Switch(label: p.domain, isOn: p.enabled) { store.toggle(category: index, domain: p.domain) }
                    .disabled(!c.enabled)
            }
        }
    }
}

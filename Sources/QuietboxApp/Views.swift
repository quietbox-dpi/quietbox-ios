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
                    IconButton(symbol: .arrowBack, label: "Geri", ink: palette.onSurface, action: back)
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

/// The ring closes when it is on.
private struct PowerButton: View {
    @Environment(\.palette) private var palette
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(palette.surfaceContainerHighest, lineWidth: 6)
                Circle()
                    .inset(by: 3)
                    .trim(from: 0, to: on ? 1 : 0)
                    .stroke(palette.primary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    // a round cap shows even at zero length
                    .opacity(on ? 1 : 0)
                    .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.5), value: on)
                Circle().fill(on ? palette.primary : palette.primaryContainer).padding(18)
                Icon(symbol: .power, size: 52).foregroundColor(on ? palette.onPrimary : palette.onPrimaryContainer)
            }
            .frame(width: 168, height: 168)
            .animation(Motion.effects, value: on)
        }
        .buttonStyle(PressStyle(ink: palette.onSurface, shape: Circle()))
        .accessibilityLabel(on ? "Kapat" : "Aç")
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
                status.frame(maxWidth: .infinity).padding(.top, 56)
                details
            }
        }
    }

    private var status: some View {
        VStack(spacing: 24) {
            PowerButton(on: tunnel.running) {
                if tunnel.running { tunnel.stop() } else { Task { await tunnel.start() } }
            }
            VStack(spacing: 4) {
                Text(tunnel.running ? "Aktif" : "Kapalı").font(.headlineMedium)
                Supporting(text: !tunnel.running ? "Açmak için düğmeye basın"
                           : tunnel.mode == .tunnel ? "Sistem tüneli çalışıyor" : "Uygulamayı kapatırsanız proxy durur")
                if let message = tunnel.message {
                    Supporting(text: message, ink: palette.error)
                }
            }
            .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder private var details: some View {
        if let c = store.config {
            TileList {
                if let profile = c.profiles.first(where: { $0.name == c.active }) {
                    link("Strateji", shownProfile(profile.name), .tune) { openTab(2) }
                } else {
                    link("Kurulumu başlat", "Bağlantınızda işe yarayan stratejiyi bulur", .setup) { open(.setup) }
                }
                let server = store.servers.first { $0.spec == c.dns_server }
                link("DNS sunucusu", server.map { "\($0.name) · \($0.protocol)" } ?? c.dns_server, .dns) { openTab(1) }
                if tunnel.mode == .proxy {
                    link("Uygulamaları bağla", "Potatso veya Wi-Fi ayarlarıyla", .link) { open(.connect) }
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
        Screen(title: "Uygulamaları bağla", subtitle: "quietbox yalnızca kendisine yönlendirilen trafiği açar. Aşağıdaki yollardan birini seçin.", back: back) {
            TileList(title: "Potatso") {
                Tile {
                    VStack(alignment: .leading, spacing: 16) {
                        step(1, "Yapılandırmayı kopyalayın.")
                        CopyButton(title: "Potatso YAML'ını kopyala", text: yaml, kind: .filled).padding(.leading, 40)
                        step(2, "Potatso'da Ana Sayfa › … › Bağlantı/Dosya ile İçe Aktar'ı açın.")
                        step(3, "Metni Bağlantı alanına yapıştırıp Devam'a dokunun ve içe aktarın.")
                        step(4, "Çıkış Modu Kural olsun, sonra Potatso'yu açın.")
                    }
                    .padding(16)
                }
                Tile {
                    Row("Kill Switch kapalı olmalı", supporting: "Açıksa bağlantı döngüye girer ve internet kesilir.", leading: { Icon(symbol: .info) })
                }
            }
            TileList(title: "Wi-Fi") {
                Tile {
                    Row("HTTP Proxy", supporting: "iOS Ayarlar › Wi-Fi › ağınız › HTTP Proxy › Elle\nSunucu 127.0.0.1, port \(tunnel.port.description). Mobil veriyi kapsamaz.")
                }
            }
            TileList(title: "Diğer uygulamalar") {
                Tile {
                    Row("SOCKS5 / HTTP", supporting: "127.0.0.1:\(tunnel.port.description)")
                    CopyButton(title: "Adresi kopyala", text: "socks5://127.0.0.1:\(tunnel.port)")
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

struct DNSView: View {
    @EnvironmentObject var store: Store

    /// One per name, with a server for each protocol.
    private var providers: [(name: String, servers: [DNSServer])] {
        store.servers.reduce(into: []) { list, s in
            if let i = list.firstIndex(where: { $0.name == s.name }) { list[i].servers.append(s) } else { list.append((s.name, [s])) }
        }
    }

    var body: some View {
        Screen(title: "DNS", subtitle: "Şifreli DNS'e (DoH, DoT) yolda müdahale edilemez, düz DNS'e ise sıkça edilir.") {
            TileList {
                ForEach(providers, id: \.name) { provider($0.name, $0.servers) }
            }
            HStack(spacing: 16) {
                MaterialButton(title: store.measuring ? "Ölçülüyor…" : "Hız testi yap", kind: .filled) { store.loadServers(measure: true) }
                    .disabled(store.measuring)
                if store.measuring { Spinner().frame(width: 24, height: 24) }
            }
            TileList {
                ExpandingTile(title: "Özel sunucu ekle", icon: .add) {
                    EntryRow(label: "Adres", placeholder: "https://…, tls://… veya IP") { spec in
                        let saved = store.edit { if !$0.dns_custom.contains(spec) { $0.dns_custom.append(spec) } }
                        if saved { store.loadServers() }
                        return saved
                    }
                }
            }
        }
    }

    private func provider(_ name: String, _ servers: [DNSServer]) -> some View {
        let current = store.config?.dns_server
        let selected = servers.contains { $0.spec == current }
        // the fastest that can be trusted; before a test, the first
        let pick = servers.min { rank($0) < rank($1) }
        return Tile(selected: selected) {
            Row(name, supporting: detail(servers), action: {
                if !selected, let pick { use(pick.spec) }
            }) {
                RadioMark(selected: selected)
            } trailing: {
                if servers.contains(where: \.best) { Badge(text: "En iyi") }
            }
            .accessibilityAddTraits(selected ? .isSelected : [])
            if selected && servers.count > 1 {
                Segments(options: servers.map { .init(id: $0.spec, title: $0.protocol, failed: $0.poisoned || $0.measured && $0.ms == nil) },
                         selected: current ?? "", select: use)
                    .padding(.leading, 56)
                    .padding(.trailing, 16)
                    .padding(.bottom, 16)
                    .transition(.opacity)
            }
        }
    }

    private func use(_ spec: String) {
        withAnimation(Motion.spatial) { _ = store.edit { $0.dns_server = spec } }
    }

    private func rank(_ s: DNSServer) -> Int { s.poisoned || s.ms == nil ? .max : s.ms! }

    private func detail(_ servers: [DNSServer]) -> String {
        servers.map { s in
            if s.poisoned { return "\(s.protocol) müdahale var" }
            if !s.measured { return s.protocol }
            return "\(s.protocol) " + (s.ms.map { "\($0) ms" } ?? "yanıt yok")
        }.joined(separator: " · ")
    }
}

// MARK: - Strategies

struct StrategiesView: View {
    @EnvironmentObject var store: Store
    @State private var expanded: String?
    @State private var adding = false
    @State private var name = ""
    @State private var strategy = ""

    var body: some View {
        Screen(title: "Stratejiler", subtitle: "Etkin profil, stratejisini tüm sitelere veya yalnızca kendi alan adlarına uygular.") {
            if let profiles = store.config?.profiles, !profiles.isEmpty {
                TileList {
                    ForEach(profiles, id: \.name, content: profile)
                }
            } else {
                Supporting(text: "Henüz profil yok. Kurulum sizin için bir tane oluşturur, isterseniz kendiniz de ekleyebilirsiniz.")
            }
            if adding {
                TileList(title: "Yeni profil") {
                    Tile {
                        VStack(alignment: .trailing, spacing: 12) {
                            OutlinedField(label: "Profil adı", placeholder: "Örn. Ev", text: $name)
                            OutlinedField(label: "Strateji bayrakları", placeholder: "--split-pos=1,midsld", text: $strategy)
                            HStack(spacing: 8) {
                                MaterialButton(title: "Vazgeç", kind: .text) { setAdding(false) }
                                MaterialButton(title: "Kaydet", kind: .filled, action: add).disabled(name.isEmpty || strategy.isEmpty)
                            }
                        }
                        .padding(16)
                    }
                }
                .transition(.opacity)
            } else {
                MaterialButton(title: "Yeni profil", icon: .add) { setAdding(true) }
            }
        }
    }

    private func profile(_ p: Config.Profile) -> some View {
        let active = store.config?.active == p.name
        let open = expanded == p.name
        return Tile(selected: active) {
            HStack(spacing: 0) {
                Row(shownProfile(p.name), supporting: p.domains.isEmpty ? "Tüm siteler" : "\(p.domains.count) alan adı",
                    action: { if !active { store.edit { $0.active = p.name } } },
                    leading: { RadioMark(selected: active) })
                .accessibilityAddTraits(active ? .isSelected : [])
                Button { withAnimation(Motion.spatial) { expanded = open ? nil : p.name } } label: {
                    ExpandArrow(expanded: open).frame(width: 48, height: 48)
                }
                .buttonStyle(PressStyle(ink: .white, shape: Circle()))
                .accessibilityLabel("Teknik detaylar: \(shownProfile(p.name))")
                .accessibilityValue(open ? "Açık" : "Kapalı")
                .padding(.trailing, 4)
            }
            if open {
                VStack(alignment: .leading, spacing: 4) {
                    Flags(text: p.strategy)
                    MaterialButton(title: "Sil", icon: .delete, kind: .error) { store.delete(profile: p.name) }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.leading, 56)
                .padding(.trailing, 8)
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
            store.notice = Notice(text: "\"\(shownProfile(stored))\" adlı bir profil zaten var.")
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
        case .audio: return "Sessiz ses"
        case .location: return "Konum"
        }
    }

    var detail: String {
        switch self {
        case .audio: return "Duyulmayan bir ses çalar. Aramalar ve ses kullanan bazı uygulamalar bunu kesebilir."
        case .location: return "Sese dokunmaz ama daha çok pil harcar. Konum izni ister ve iOS konum göstergesini açar. Konumunuz kaydedilmez."
        }
    }
}

struct SettingsView: View {
    let open: (Page) -> Void
    @Environment(\.palette) private var palette
    @EnvironmentObject var store: Store
    @EnvironmentObject var tunnel: TunnelManager

    var body: some View {
        Screen(title: "Ayarlar") {
            TileList(title: "Bağlantı") {
                Tile {
                    Row("Kurulum", supporting: "Bağlantıyı yeniden test eder, DNS sunucusunu ve stratejiyi seçer", action: { open(.setup) }) {
                        Icon(symbol: .setup)
                    } trailing: {
                        Icon(symbol: .chevronRight)
                    }
                }
                ExpandingTile(title: "Proxy portu", supporting: String(tunnel.port), icon: .lan) {
                    Supporting(text: "1024–65535 arasında bir sayı girin. Proxy'yi kullanan uygulamalarda da güncelleyin.")
                    EntryRow(label: "Port", placeholder: String(tunnel.port), button: "Uygula", valid: { UInt16($0) ?? 0 >= 1024 }) { text in
                        guard let port = UInt16(text) else { return false }
                        tunnel.port = port
                        Task { await tunnel.restart() }
                        return true
                    }
                    .keyboardType(.numberPad)
                }
                if tunnel.mode == .proxy && tunnel.running {
                    ExpandingTile(title: "Bağlantı günlüğü", icon: .log) {
                        TimelineView(.periodic(from: .now, by: 2)) { _ in Flags(text: qbTake(qb_proxy_log()) ?? "") }
                    }
                }
            }
            if tunnel.mode == .proxy { background }
            appearance
            TileList(title: "Hakkında") {
                Tile {
                    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                    Row("quietbox \(version ?? "")", supporting: tunnel.mode == .tunnel ? "Sistem tüneli" : "Yerel SOCKS5 / HTTP proxy",
                        leading: { Icon(symbol: .info) })
                }
            }
        }
    }

    private var background: some View {
        TileList(title: "Arka planda çalışma") {
            ForEach(KeepAliveMethod.allCases, id: \.self) { method in
                let selected = tunnel.keepAliveMethod == method
                Tile(selected: selected) {
                    Row(method.title, supporting: method.detail, action: { tunnel.keepAliveMethod = method }, leading: { RadioMark(selected: selected) })
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            if tunnel.locationDenied {
                Tile {
                    Supporting(text: "Konum izni yok, sessiz ses kullanılıyor. İzni iOS Ayarlar › Gizlilik › Konum Servisleri bölümünden verebilirsiniz.", ink: palette.error)
                        .padding(16)
                }
            }
        }
    }

    private var appearance: some View {
        let current = store.config.flatMap { Accent.parse($0.accent) } ?? Accent.fallback
        return TileList(title: "Görünüm") {
            Tile {
                Segments(options: [.init(id: "system", title: "Sistem"), .init(id: "dark", title: "Koyu"), .init(id: "light", title: "Açık")],
                         selected: store.config?.theme ?? "dark") { theme in _ = store.edit { $0.theme = theme } }
                    .padding(12)
            }
            Tile {
                HStack(spacing: 0) {
                    ForEach(Accent.presets, id: \.rgb) { swatch($0.rgb, $0.name, selected: $0.rgb == current) }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 12)
            }
            ExpandingTile(title: "Özel renk", supporting: Accent.hex(current), icon: .palette) {
                EntryRow(label: "Renk kodu", placeholder: Accent.hex(current), button: "Uygula", valid: { Accent.parse($0) != nil }) {
                    Accent.parse($0).map(setAccent) ?? false
                }
            }
        }
    }

    /// The selected colour turns from a circle into a rounded square.
    private func swatch(_ rgb: UInt32, _ name: String, selected: Bool) -> some View {
        Button { _ = setAccent(rgb) } label: {
            RoundedRectangle(cornerRadius: selected ? 12 : 18, style: .circular)
                .fill(Color(hex: rgb))
                .frame(width: 36, height: 36)
                .overlay { Icon(symbol: .check, size: 20).foregroundColor(Color(hex: 0x16380C)).scaleEffect(selected ? 1 : 0) }
                .frame(maxWidth: .infinity, minHeight: 48)
                .animation(Motion.spatial, value: selected)
        }
        .buttonStyle(PressStyle(ink: palette.onSurface, shape: Circle()))
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func setAccent(_ rgb: UInt32) -> Bool {
        store.edit { $0.accent = Accent.hex(rgb) }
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

    var body: some View {
        Screen(title: welcome ? "quietbox'a hoş geldiniz" : "Kurulum",
               subtitle: "Bağlantınızda nelerin engellendiğini ve bunların nasıl açılacağını bulur. Başlamadan önce diğer VPN'leri kapatın ve bitene kadar uygulamada kalın.",
               back: welcome || store.scanning ? nil : leave) {
            TileList {
                Tile {
                    VStack(alignment: .leading, spacing: 16) {
                        step(.dns, "DNS sunucularını karşılaştır")
                        step(.sites, "Siteleri kontrol et")
                        step(.strategies, "Strateji bul")
                        if store.phase == .strategies {
                            VStack(alignment: .leading, spacing: 8) {
                                LinearProgress(value: store.progress)
                                Text(store.trying).font(.bodySmall).foregroundColor(palette.onSurfaceVariant)
                            }
                            .padding(.leading, 40)
                            .transition(.opacity)
                        }
                        actions
                    }
                    .padding(16)
                }
            }
            if store.phase == .done, let result = store.result {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Kurulum tamamlandı").font(.titleMedium)
                    Text(result.text).font(.bodyMedium)
                    if let strategy = result.strategy { Flags(text: strategy) }
                }
                .foregroundColor(palette.onPrimaryContainer)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.primaryContainer, in: RoundedRectangle(cornerRadius: Metrics.outerRadius, style: .circular))
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            TileList(title: "Test edilecek siteler") {
                ForEach(Array((store.config?.categories ?? []).enumerated()), id: \.element.name) { category($0.offset, $0.element) }
                if !store.scanning {
                    Tile {
                        EntryRow(label: "Eklenecek site", placeholder: "ornek.com") { store.add(site: $0) }
                            .keyboardType(.URL)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                    }
                }
            }
        }
        .animation(Motion.spatial, value: store.phase)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            switch store.phase {
            case .idle:
                MaterialButton(title: "Başlat", kind: .filled) { store.scan() }
                if welcome { MaterialButton(title: "Şimdilik atla", kind: .text, action: leave) }
            case .done:
                MaterialButton(title: "quietbox'ı aç", kind: .filled, action: start)
                MaterialButton(title: "Tekrar çalıştır") { store.scan() }
            default:
                MaterialButton(title: "Vazgeç") { store.cancelScan() }
            }
        }
    }

    private func step(_ phase: SetupPhase, _ text: String) -> some View {
        let done = store.phase.rawValue > phase.rawValue
        let now = store.phase == phase
        return HStack(spacing: 16) {
            ZStack {
                if now {
                    Spinner()
                } else {
                    Circle().strokeBorder(palette.outline, lineWidth: 2)
                    Circle().fill(palette.primary).scaleEffect(done ? 1 : 0)
                    Icon(symbol: .check, size: 18).foregroundColor(palette.onPrimary).scaleEffect(done ? 1 : 0)
                }
            }
            .frame(width: 24, height: 24)
            Text(text)
                .font(now ? .titleMedium : .bodyLarge)
                .foregroundColor(done || now ? palette.onSurface : palette.onSurfaceVariant)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text + (done ? ", tamamlandı" : now ? ", sürüyor" : ", bekliyor"))
    }

    private func category(_ index: Int, _ c: Config.Category) -> some View {
        let title = shownCategory(c.name)
        let open = expanded == c.name
        let active = c.enabled ? c.probes.filter(\.enabled).count : 0
        return Tile {
            HStack(spacing: 0) {
                Row(title, supporting: "\(active) / \(c.probes.count) site", action: {
                    withAnimation(Motion.spatial) { expanded = open ? nil : c.name }
                }, leading: { ExpandArrow(expanded: open) })
                .accessibilityValue(open ? "Açık" : "Kapalı")
                // nothing can be changed during the test
                if !store.scanning {
                    Switch(label: title, isOn: c.enabled) { store.toggle(category: index) }
                        .padding(.trailing, 16)
                        .transition(.opacity)
                }
            }
            if open {
                VStack(spacing: 0) {
                    if c.probes.isEmpty {
                        Supporting(text: "Eklediğiniz siteler burada görünür.").frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    }
                    ForEach(c.probes, id: \.domain) { site($0, in: c, index) }
                }
                .padding(.leading, 56)
                .padding(.trailing, 16)
                .padding(.bottom, 8)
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
                Badge(text: state, ink: state == "Erişilebilir" ? nil : state == "Engelli" ? palette.error : palette.warn)
            }
            if c.name == "Custom sites" && !store.scanning {
                IconButton(symbol: .close, label: "Kaldır: \(p.domain)") { store.remove(site: p.domain) }
            }
            if !store.scanning {
                Switch(label: p.domain, isOn: p.enabled) { store.toggle(category: index, domain: p.domain) }
                    .disabled(!c.enabled)
            }
        }
    }
}

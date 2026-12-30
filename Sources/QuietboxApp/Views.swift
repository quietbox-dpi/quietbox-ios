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
        .accessibilityLabel(on ? tr("Kapat", "Turn off", "Выключить") : tr("Aç", "Turn on", "Включить"))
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
                Text(tunnel.running ? tr("Aktif", "On", "Включено") : tr("Kapalı", "Off", "Выключено")).font(.headlineMedium)
                Supporting(text: !tunnel.running ? tr("Açmak için düğmeye basın", "Press the button to turn it on", "Нажмите кнопку, чтобы включить")
                           : tunnel.mode == .tunnel ? tr("Sistem tüneli çalışıyor", "The system tunnel is running", "Системный туннель работает") : tr("Uygulamayı kapatırsanız proxy durur", "Closing the app stops the proxy", "Если закрыть приложение, прокси остановится"))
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

struct DNSView: View {
    @EnvironmentObject var store: Store

    /// One per name, with a server for each protocol.
    private var providers: [(name: String, servers: [DNSServer])] {
        store.servers.reduce(into: []) { list, s in
            if let i = list.firstIndex(where: { $0.name == s.name }) { list[i].servers.append(s) } else { list.append((s.name, [s])) }
        }
    }

    var body: some View {
        Screen(title: "DNS", subtitle: tr("Şifreli DNS'e (DoH, DoT) yolda müdahale edilemez, düz DNS'e ise sıkça edilir.", "Encrypted DNS (DoH, DoT) cannot be tampered with on the way; plain DNS often is.", "Шифрованный DNS (DoH, DoT) нельзя подменить по пути, а обычный DNS подменяют часто.")) {
            TileList {
                ForEach(providers, id: \.name) { provider($0.name, $0.servers) }
            }
            HStack(spacing: 16) {
                MaterialButton(title: store.measuring ? tr("Ölçülüyor…", "Measuring…", "Измерение…") : tr("Hız testi yap", "Run speed test", "Проверить скорость"), kind: .filled) { store.loadServers(measure: true) }
                    .disabled(store.measuring)
                if store.measuring { Spinner().frame(width: 24, height: 24) }
            }
            TileList {
                ExpandingTile(title: tr("Özel sunucu ekle", "Add a custom server", "Добавить свой сервер"), icon: .add) {
                    EntryRow(label: tr("Adres", "Address", "Адрес"), placeholder: tr("https://…, tls://… veya IP", "https://…, tls://… or IP", "https://…, tls://… или IP")) { spec in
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
                if servers.contains(where: \.best) { Badge(text: tr("En iyi", "Best", "Лучший")) }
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
            if s.poisoned { return tr("\(s.protocol) müdahale var", "\(s.protocol) tampered", "\(s.protocol) подмена") }
            if !s.measured { return s.protocol }
            return "\(s.protocol) " + (s.ms.map { "\($0) ms" } ?? tr("yanıt yok", "no answer", "нет ответа"))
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
        Screen(title: tr("Stratejiler", "Strategies", "Стратегии"), subtitle: tr("Etkin profil, stratejisini tüm sitelere veya yalnızca kendi alan adlarına uygular.", "The active profile applies its strategy to all sites, or only to its own domains.", "Активный профиль применяет свою стратегию ко всем сайтам или только к своим доменам.")) {
            if let profiles = store.config?.profiles, !profiles.isEmpty {
                TileList {
                    ForEach(profiles, id: \.name, content: profile)
                }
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
                MaterialButton(title: tr("Yeni profil", "New profile", "Новый профиль"), icon: .add) { setAdding(true) }
            }
        }
    }

    private func profile(_ p: Config.Profile) -> some View {
        let active = store.config?.active == p.name
        let open = expanded == p.name
        return Tile(selected: active) {
            HStack(spacing: 0) {
                Row(shownProfile(p.name), supporting: p.domains.isEmpty ? tr("Tüm siteler", "All sites", "Все сайты") : tr("\(p.domains.count) alan adı", "Domains: \(p.domains.count)", "Домены: \(p.domains.count)"),
                    action: { if !active { store.edit { $0.active = p.name } } },
                    leading: { RadioMark(selected: active) })
                .accessibilityAddTraits(active ? .isSelected : [])
                Button { withAnimation(Motion.spatial) { expanded = open ? nil : p.name } } label: {
                    ExpandArrow(expanded: open).frame(width: 48, height: 48)
                }
                .buttonStyle(PressStyle(ink: .white, shape: Circle()))
                .accessibilityLabel(tr("Teknik detaylar: \(shownProfile(p.name))", "Technical details: \(shownProfile(p.name))", "Технические подробности: \(shownProfile(p.name))"))
                .accessibilityValue(open ? tr("Açık", "Open", "Открыто") : tr("Kapalı", "Closed", "Закрыто"))
                .padding(.trailing, 4)
            }
            if open {
                VStack(alignment: .leading, spacing: 4) {
                    Flags(text: p.strategy)
                    MaterialButton(title: tr("Sil", "Delete", "Удалить"), icon: .delete, kind: .error) { store.delete(profile: p.name) }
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
    @Environment(\.palette) private var palette
    @EnvironmentObject var store: Store
    @EnvironmentObject var tunnel: TunnelManager

    var body: some View {
        Screen(title: tr("Ayarlar", "Settings", "Настройки")) {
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
                    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                    Row("quietbox \(version ?? "")", supporting: tunnel.mode == .tunnel ? tr("Sistem tüneli", "System tunnel", "Системный туннель") : tr("Yerel SOCKS5 / HTTP proxy", "Local SOCKS5 / HTTP proxy", "Локальный прокси SOCKS5 / HTTP"),
                        leading: { Icon(symbol: .info) })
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
                         selected: store.config?.theme ?? "dark") { theme in _ = store.edit { $0.theme = theme } }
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
        Screen(title: welcome ? tr("quietbox'a hoş geldiniz", "Welcome to quietbox", "Добро пожаловать в quietbox") : tr("Kurulum", "Setup", "Настройка"),
               subtitle: tr("Bağlantınızda nelerin engellendiğini ve bunların nasıl açılacağını bulur. Başlamadan önce diğer VPN'leri kapatın ve bitene kadar uygulamada kalın.", "Finds out what is blocked on your connection and how to unblock it. Turn off other VPNs before you start, and stay in the app until it is done.", "Определяет, что заблокировано на вашем подключении и как это открыть. Перед началом отключите другие VPN и не выходите из приложения до завершения."),
               back: welcome || store.scanning ? nil : leave) {
            TileList {
                Tile {
                    VStack(alignment: .leading, spacing: 16) {
                        step(.dns, tr("DNS sunucularını karşılaştır", "Compare DNS servers", "Сравнить DNS-серверы"))
                        step(.sites, tr("Siteleri kontrol et", "Check the sites", "Проверить сайты"))
                        step(.strategies, tr("Strateji bul", "Find a strategy", "Найти стратегию"))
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
                    Text(tr("Kurulum tamamlandı", "Setup is done", "Настройка завершена")).font(.titleMedium)
                    Text(result.text).font(.bodyMedium)
                    if let strategy = result.strategy { Flags(text: strategy) }
                }
                .foregroundColor(palette.onPrimaryContainer)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.primaryContainer, in: RoundedRectangle(cornerRadius: Metrics.outerRadius, style: .circular))
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            TileList(title: tr("Test edilecek siteler", "Sites to test", "Сайты для проверки")) {
                ForEach(Array((store.config?.categories ?? []).enumerated()), id: \.element.name) { category($0.offset, $0.element) }
                if !store.scanning {
                    Tile {
                        EntryRow(label: tr("Eklenecek site", "Site to add", "Добавить сайт"), placeholder: tr("ornek.com", "example.com", "example.com")) { store.add(site: $0) }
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
                MaterialButton(title: tr("Başlat", "Start", "Начать"), kind: .filled) { store.scan() }
                if welcome { MaterialButton(title: tr("Şimdilik atla", "Skip for now", "Пропустить"), kind: .text, action: leave) }
            case .done:
                MaterialButton(title: tr("quietbox'ı aç", "Start quietbox", "Запустить quietbox"), kind: .filled, action: start)
                MaterialButton(title: tr("Tekrar çalıştır", "Run again", "Повторить")) { store.scan() }
            default:
                MaterialButton(title: tr("Vazgeç", "Cancel", "Отмена")) { store.cancelScan() }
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
        .accessibilityLabel(text + (done ? tr(", tamamlandı", ", done", ", готово") : now ? tr(", sürüyor", ", in progress", ", выполняется") : tr(", bekliyor", ", waiting", ", ожидает")))
    }

    private func category(_ index: Int, _ c: Config.Category) -> some View {
        let title = shownCategory(c.name)
        let open = expanded == c.name
        let active = c.enabled ? c.probes.filter(\.enabled).count : 0
        return Tile {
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
            if open {
                VStack(spacing: 0) {
                    if c.probes.isEmpty {
                        Supporting(text: tr("Eklediğiniz siteler burada görünür.", "Sites you add appear here.", "Здесь появятся добавленные вами сайты.")).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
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

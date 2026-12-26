import QuietboxFFI
import QuietboxShared
import SwiftUI
import UIKit

/// Title, the last error and the content, scrollable.
private struct Screen<Content: View>: View {
    @Environment(\.palette) private var palette
    @EnvironmentObject var store: Store
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(title).font(.largeTitle).accessibilityAddTraits(.isHeader)
                if let error = store.error {
                    Card(tone: .error) { Text(error) }
                }
                content
            }
            .foregroundColor(palette.onSurface)
            .padding(Metrics.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.surface.ignoresSafeArea())
    }
}

private enum CardTone {
    case normal, high, active, error

    func background(_ palette: Palette) -> Color {
        switch self {
        case .normal: return palette.surfaceContainer
        case .high: return palette.surfaceContainerHigh
        case .active: return palette.primaryContainer
        case .error: return Palette.errorContainer
        }
    }

    func foreground(_ palette: Palette) -> Color {
        switch self {
        case .normal, .high: return palette.onSurface
        case .active: return palette.onPrimaryContainer
        case .error: return Palette.onErrorContainer
        }
    }
}

private struct Card<Content: View>: View {
    @Environment(\.palette) private var palette
    var tone = CardTone.normal
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .foregroundColor(tone.foreground(palette))
            .background(tone.background(palette))
            .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }
}

private struct Hairline: View {
    @Environment(\.palette) private var palette
    var body: some View {
        palette.outlineVariant.frame(height: 1).accessibilityHidden(true)
    }
}

/// Side by side, or stacked when the text is too large for that.
private struct AdaptiveRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var content: Content

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) { content }
        } else {
            HStack(spacing: 8) { content }
        }
    }
}

private struct ButtonLabel: View {
    let title: String
    let icon: String?

    var body: some View {
        if let icon { Label(title, systemImage: icon) } else { Text(title) }
    }
}

private struct PrimaryButton: View {
    @Environment(\.palette) private var palette
    let title: String
    var icon: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) { ButtonLabel(title: title, icon: icon) }
            .buttonStyle(CapsuleButtonStyle(background: palette.primary, foreground: palette.onPrimary, fullWidth: true))
    }
}

private struct TonalButton: View {
    @Environment(\.palette) private var palette
    let title: String
    var icon: String?
    var background: Color?
    var foreground: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) { ButtonLabel(title: title, icon: icon) }
            .buttonStyle(CapsuleButtonStyle(background: background ?? palette.secondaryContainer, foreground: foreground ?? palette.onSecondaryContainer))
    }
}

private struct TextButton: View {
    @Environment(\.palette) private var palette
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action).buttonStyle(CapsuleButtonStyle(foreground: palette.primary))
    }
}

private struct Badge: View {
    @Environment(\.palette) private var palette
    let text: String
    var background: Color?
    var foreground: Color?

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundColor(foreground ?? palette.onSecondaryContainer)
            .background(background ?? palette.secondaryContainer)
            .clipShape(Capsule())
            // a long text beside it wraps first
            .layoutPriority(1)
    }
}

private struct Field: View {
    @Environment(\.palette) private var palette
    var label: String?
    let placeholder: String
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.fieldRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            if let label {
                Text(label).font(.subheadline).foregroundColor(palette.onSurfaceVariant).accessibilityHidden(true)
            }
            TextField(label ?? placeholder, text: $text, prompt: Text(placeholder).foregroundColor(palette.onSurfaceVariant.opacity(0.7)))
                .focused($focused)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .foregroundColor(palette.onSurface)
                .padding(14)
                .background(palette.surfaceContainerHigh, in: shape)
                .overlay(shape.strokeBorder(focused ? palette.primary : palette.outlineVariant))
                // the padding is not part of the text field
                .contentShape(shape)
                .onTapGesture { focused = true }
        }
    }
}

private struct InfoRow<Value: View>: View {
    @Environment(\.palette) private var palette
    let label: String
    @ViewBuilder var value: Value

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label).foregroundColor(palette.onSurfaceVariant)
            Spacer(minLength: 0)
            value.multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct TechnicalDetails: View {
    var title = "Teknik detaylar"
    let lines: [String]

    var body: some View {
        DisclosureGroup(title) {
            ForEach(lines, id: \.self) {
                Text($0)
                    .font(.footnote.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
            }
        }
        .font(.subheadline)
    }
}

private struct HelpRow: View {
    @Environment(\.palette) private var palette
    let icon: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(palette.primary)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.medium))
                Text(text).font(.subheadline).foregroundColor(palette.onSurfaceVariant)
            }
        }
    }
}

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

    var note: String {
        switch self {
        case .audio: return "Arka planda açık kalabilmek için quietbox sessiz ses çalar. Uygulamayı kapatırsanız proxy durur."
        case .location: return "Arka planda açık kalabilmek için quietbox konum hizmetini kullanır. Uygulamayı kapatırsanız proxy durur."
        }
    }
}

private struct SelectionMark: View {
    @Environment(\.palette) private var palette
    let selected: Bool

    var body: some View {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .foregroundColor(selected ? palette.primary : palette.onSurfaceVariant)
            .frame(width: 28, alignment: .leading)
            .accessibilityHidden(true)
    }
}

/// One line while the proxy is stopped; the address comes to the front once it runs.
private struct ProxyHelp: View {
    @Environment(\.palette) private var palette
    @EnvironmentObject var tunnel: TunnelManager
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Card {
                if tunnel.running {
                    Text("Yerel proxy").font(.headline)
                    addressRow
                }
                DisclosureGroup("Yerel proxy nasıl kullanılır?") {
                    VStack(alignment: .leading, spacing: 12) {
                        if !tunnel.running { addressRow }
                        HelpRow(icon: "wifi", title: "Wi-Fi Proxy",
                                text: "Ayarlar › Wi-Fi › ağınız › HTTP Proxy › Elle\nSunucu: 127.0.0.1, port: \(String(tunnel.port))")
                        HelpRow(icon: "arrow.triangle.branch", title: "Potatso / Shadowrocket",
                                text: "SOCKS5 sunucusu olarak ekleyin ve Global modu seçin. Kill Switch kapalı olmalı, yoksa bağlantı döngüye girer. Roblox gibi oyunlar için sunucuda UDP seçeneği varsa açın.")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)
                }
                .font(.subheadline)
            }
            if tunnel.running {
                Text(tunnel.keepAliveMethod.note)
                    .font(.footnote)
                    .foregroundColor(palette.onSurfaceVariant)
                    .padding(.horizontal, 16)
            }
        }
        .onChange(of: tunnel.port) { _ in copied = false }
    }

    private var addressRow: some View {
        AdaptiveRow {
            Text("127.0.0.1:\(String(tunnel.port))")
                .font(.footnote.monospaced())
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(palette.surfaceContainerHighest)
                .clipShape(Capsule())
            TonalButton(title: copied ? "Kopyalandı" : "Adresi kopyala", icon: copied ? "checkmark" : "doc.on.doc") {
                UIPasteboard.general.string = "socks5://127.0.0.1:\(tunnel.port)"
                copied = true
            }
        }
        // one line each, so both stay at the minimum height
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

struct HomeView: View {
    @Environment(\.palette) private var palette
    let openSetup: () -> Void
    @EnvironmentObject var store: Store
    @EnvironmentObject var tunnel: TunnelManager
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Screen(title: "quietbox") {
            // regular width: iPhone Duo's inner display and iPad; one column each side of the fold
            if sizeClass == .regular {
                HStack(alignment: .top, spacing: 48) {
                    VStack(spacing: 16) { status; button }
                    details
                }
            } else {
                status
                button
                details
            }
        }
    }

    private var status: some View {
        Card(tone: tunnel.running ? .active : .high) {
            HStack(spacing: 16) {
                Image(systemName: tunnel.running ? "checkmark.shield.fill" : "shield.slash")
                    .font(.title2)
                    .frame(width: 48, height: 48)
                    .foregroundColor(tunnel.running ? palette.onPrimary : palette.onSecondaryContainer)
                    .background(tunnel.running ? palette.primary : palette.secondaryContainer)
                    .clipShape(Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tunnel.running ? "Aktif" : "Kapalı").font(.title2.weight(.medium))
                    Text(!tunnel.running ? "Açmak için düğmeye basın"
                         : tunnel.mode == .tunnel ? "Sistem tüneli çalışıyor" : "Proxy 127.0.0.1:\(String(tunnel.port))")
                }
            }
            if let message = tunnel.message {
                Text(message).font(.footnote)
            }
            if tunnel.running && tunnel.mode == .proxy {
                TimelineView(.periodic(from: .now, by: 2)) { _ in
                    TechnicalDetails(title: "Bağlantı günlüğü", lines: [qbTake(qb_proxy_log()) ?? ""])
                }
            }
        }
    }

    private var button: some View {
        PrimaryButton(title: tunnel.running ? "Kapat" : "Aç", icon: "power") {
            if tunnel.running { tunnel.stop() } else { Task { await tunnel.start() } }
        }
    }

    private var details: some View {
        VStack(spacing: 16) {
            if let c = store.config {
                Card {
                    let profile = c.profiles.first { $0.name == c.active }
                    InfoRow(label: "Etkin profil") { Text(profile.map { shownProfile($0.name) } ?? "Yok") }
                    let server = store.servers.first { $0.spec == c.dns_server }
                    InfoRow(label: "DNS sunucusu") { Text(server.map { "\($0.name) · \($0.protocol)" } ?? c.dns_server) }
                    if let profile {
                        InfoRow(label: "Kapsanan alan adları") {
                            if profile.domains.isEmpty { Badge(text: "Tüm siteler") } else { Text(String(profile.domains.count)) }
                        }
                    } else {
                        Text("Kurulum, bağlantınızda işe yarayan stratejiyi bulur.").font(.footnote)
                        TonalButton(title: "Kurulumu başlat", icon: "wand.and.stars", action: openSetup)
                    }
                    TechnicalDetails(lines: [c.dns_server] + (profile.map { [$0.strategy] } ?? []))
                }
            }
            if tunnel.mode == .proxy {
                ProxyHelp()
            }
        }
    }
}

struct DNSView: View {
    @Environment(\.palette) private var palette
    @EnvironmentObject var store: Store
    @State private var custom = ""

    var body: some View {
        Screen(title: "DNS") {
            Text("Şifreli DNS'e (DoH, DoT) yolda müdahale edilemez, düz DNS'e ise sıkça edilir.")
            PrimaryButton(title: store.measuring ? "Ölçülüyor…" : "Hız testi yap") { store.loadServers(measure: true) }
                .disabled(store.measuring)
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(store.servers) { s in
                        if s.id != store.servers.first?.id { Hairline().padding(.leading, 52) }
                        row(s)
                    }
                }
            }
            Card {
                Text("Özel sunucu").font(.headline)
                Text("DoH için https://…, DoT için tls://… ya da bir IP adresi girin.")
                    .font(.footnote)
                    .foregroundColor(palette.onSurfaceVariant)
                AdaptiveRow {
                    Field(placeholder: "Sunucu adresi", text: $custom)
                    TonalButton(title: "Ekle", icon: "plus") { add() }
                        .disabled(custom.isEmpty)
                        .layoutPriority(1)
                }
            }
        }
    }

    private func row(_ s: DNSServer) -> some View {
        let selected = store.config?.dns_server == s.spec
        return Button { store.edit { $0.dns_server = s.spec } } label: {
            HStack(spacing: 8) {
                SelectionMark(selected: selected)
                Text(s.name)
                Badge(text: s.protocol, background: palette.surfaceContainerHighest, foreground: palette.onSurfaceVariant)
                Spacer(minLength: 0)
                if s.best { Badge(text: "En iyi") }
                if s.poisoned { Badge(text: "Müdahale", background: Palette.errorContainer, foreground: Palette.onErrorContainer) }
                if s.measured {
                    Text(s.ms.map { "\($0) ms" } ?? "Yanıt yok")
                        .font(.footnote.monospacedDigit())
                        .foregroundColor(s.ms == nil ? Palette.error : palette.onSurfaceVariant)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func add() {
        let spec = custom.trimmingCharacters(in: .whitespaces)
        if store.edit({ if !$0.dns_custom.contains(spec) { $0.dns_custom.append(spec) } }) {
            custom = ""
            store.loadServers()
        }
    }
}

struct StrategiesView: View {
    @Environment(\.palette) private var palette
    @EnvironmentObject var store: Store
    @State private var name = ""
    @State private var strategy = ""
    @State private var deleting = ""
    @State private var confirmingDelete = false

    var body: some View {
        Screen(title: "Stratejiler") {
            Text("Etkin profil, stratejisini tüm sitelere veya yalnızca kendi alan adlarına uygular.")
            if store.config?.profiles.isEmpty == true {
                Card { Text("Henüz profil yok. Kurulum sizin için bir tane oluşturur; isterseniz aşağıdan kendiniz de ekleyebilirsiniz.") }
            }
            ForEach(store.config?.profiles ?? [], id: \.name) { p in
                let active = store.config?.active == p.name
                Card(tone: active ? .active : .normal) {
                    HStack {
                        Text(shownProfile(p.name)).font(.headline)
                        Spacer()
                        if active { Badge(text: "Etkin", background: palette.primary, foreground: palette.onPrimary) }
                    }
                    Text(p.domains.isEmpty ? "Tüm siteler" : "\(p.domains.count) alan adı")
                    TechnicalDetails(lines: [p.strategy])
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        TonalButton(title: "Sil", icon: "trash", background: Palette.errorContainer, foreground: Palette.onErrorContainer) {
                            deleting = p.name
                            confirmingDelete = true
                        }
                        if !active {
                            TonalButton(title: "Kullan") { store.edit { $0.active = p.name } }
                        }
                    }
                }
            }
            Card {
                Text("Yeni profil").font(.headline)
                Field(label: "Profil adı", placeholder: "Örn. Ev", text: $name)
                Field(label: "Strateji bayrakları", placeholder: "--split-pos=1,midsld", text: $strategy)
                TonalButton(title: "Kaydet") { add() }
                    .disabled(name.isEmpty || strategy.isEmpty)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .alert("\"\(shownProfile(deleting))\" profili silinsin mi?", isPresented: $confirmingDelete) {
            Button("Sil", role: .destructive) {
                store.edit { c in c.profiles.removeAll { $0.name == deleting } }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Bu işlem geri alınamaz.")
        }
    }

    private func add() {
        let stored = storedProfile(name.trimmingCharacters(in: .whitespaces))
        if store.config?.profiles.contains(where: { $0.name == stored }) == true {
            store.error = "\"\(shownProfile(stored))\" adlı bir profil zaten var."
            return
        }
        let saved = store.edit { c in
            c.profiles.append(.init(name: stored, strategy: strategy, domains: []))
            if !c.profiles.contains(where: { $0.name == c.active }) { c.active = stored }
        }
        if saved {
            name = ""
            strategy = ""
        }
    }
}

struct SettingsView: View {
    @Environment(\.palette) private var palette
    @EnvironmentObject var store: Store
    @EnvironmentObject var tunnel: TunnelManager
    @State private var port = ""
    @State private var accent = ""

    private var validPort: UInt16? { UInt16(port).flatMap { $0 >= 1024 ? $0 : nil } }

    var body: some View {
        Screen(title: "Ayarlar") {
            appearance
            Card {
                Text("Mod").font(.headline)
                Text(tunnel.mode == .tunnel ? "Sistem tüneli (ücretli Apple Developer hesabı)" : "Yerel SOCKS5 / HTTP proxy")
            }
            Card {
                Text("Proxy portu").font(.headline)
                Text("Yerel proxy'nin bağlantıları dinlediği port. Değiştirirseniz proxy'yi kullanan uygulamalarda da güncelleyin.")
                    .font(.footnote)
                    .foregroundColor(palette.onSurfaceVariant)
                Field(placeholder: String(tunnel.port), text: $port)
                    .keyboardType(.numberPad)
                Text("1024–65535 arasında bir sayı girin.")
                    .font(.footnote)
                    .foregroundColor(port.isEmpty || validPort != nil ? palette.onSurfaceVariant : Palette.error)
                TonalButton(title: "Uygula") {
                    guard let p = validPort else { return }
                    tunnel.port = p
                    port = ""
                    Task { await tunnel.restart() }
                }
                .disabled(validPort == nil)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if tunnel.mode == .proxy { background }
            Card {
                Text("Hakkında").font(.headline)
                InfoRow(label: "Uygulama") { Text("quietbox") }
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    InfoRow(label: "Sürüm") { Text(version) }
                }
            }
        }
    }

    private var appearance: some View {
        Card {
            let current = store.config.flatMap { Accent.parse($0.accent) } ?? Accent.fallback
            Text("Görünüm").font(.headline)
            Text("Vurgu rengi")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], alignment: .leading, spacing: 8) {
                ForEach(Accent.presets, id: \.rgb) { preset in
                    let selected = preset.rgb == current
                    Button { setAccent(preset.rgb) } label: {
                        Circle()
                            .fill(Color(hex: preset.rgb))
                            .frame(width: 32, height: 32)
                            .overlay {
                                if selected { Image(systemName: "checkmark").font(.footnote.bold()).foregroundColor(palette.onPrimary) }
                            }
                            .padding(4)
                            .overlay(Circle().strokeBorder(selected ? palette.onSurface : .clear, lineWidth: 2))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(preset.name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Hairline()
            Field(label: "Özel renk", placeholder: Accent.hex(current), text: $accent)
            Text("#9BD48A gibi altı haneli bir kod girin.")
                .font(.footnote)
                .foregroundColor(accent.isEmpty || Accent.parse(accent) != nil ? palette.onSurfaceVariant : Palette.error)
            TonalButton(title: "Uygula") {
                if let rgb = Accent.parse(accent), setAccent(rgb) { accent = "" }
            }
            .disabled(Accent.parse(accent) == nil)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    @discardableResult
    private func setAccent(_ rgb: UInt32) -> Bool {
        store.edit { $0.accent = Accent.hex(rgb) }
    }

    private var background: some View {
        Card {
            Text("Arka planda çalışma").font(.headline)
            Text("iOS arka plandaki uygulamaları durdurur. Proxy'nin açık kalması için bir yöntem seçin.")
                .font(.footnote)
                .foregroundColor(palette.onSurfaceVariant)
            ForEach(KeepAliveMethod.allCases, id: \.self) { method in
                let selected = tunnel.keepAliveMethod == method
                Button { tunnel.keepAliveMethod = method } label: {
                    HStack(spacing: 8) {
                        SelectionMark(selected: selected)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(method.title)
                            Text(method.detail).font(.footnote).foregroundColor(palette.onSurfaceVariant)
                        }
                        Spacer(minLength: 0)
                    }
                    .multilineTextAlignment(.leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            if tunnel.locationDenied {
                Text("Konum izni yok, sessiz ses kullanılıyor. İzni iOS Ayarlar › Gizlilik › Konum Servisleri bölümünden verebilirsiniz.")
                    .font(.footnote)
                    .foregroundColor(Palette.error)
            }
        }
    }
}

struct SetupView: View {
    @Environment(\.palette) private var palette
    @EnvironmentObject var store: Store
    @EnvironmentObject var tunnel: TunnelManager
    /// Leaves the welcome screen; nil in the Kurulum tab.
    var finish: (() -> Void)?

    var body: some View {
        Screen(title: finish == nil ? "Kurulum" : "quietbox'a hoş geldiniz") {
            Text("Bağlantınızda nelerin engellendiğini ve bunların nasıl açılacağını bulur. Başlamadan önce diğer VPN'leri kapatın ve bitene kadar uygulamada kalın.")
            if store.scanning {
                Card {
                    Text(store.step)
                    ProgressView(value: store.progress).tint(palette.primary)
                    TextButton(title: "Vazgeç") { store.cancelScan() }
                }
            } else if let result = store.result {
                Card(tone: .active) { Text(result) }
                if let finish { PrimaryButton(title: "Ana Sayfa'ya geç", action: finish) }
                TonalButton(title: "Kurulumu tekrar çalıştır") { store.scan() }
            } else {
                PrimaryButton(title: "Başlat") { store.scan() }
                if let finish {
                    TonalButton(title: "Şimdilik atla", action: finish).frame(maxWidth: .infinity)
                }
            }
            Text("Test edilecek siteler").font(.headline)
            ForEach(Array((store.config?.categories ?? []).enumerated()), id: \.offset) { i, c in
                if finish == nil || !c.probes.isEmpty {
                    Card {
                        Toggle(shownCategory(c.name), isOn: Binding(get: { c.enabled }, set: { _ in store.toggle(category: i) }))
                            .font(.headline)
                        // the welcome screen only asks for categories
                        let probes = finish == nil ? c.probes : []
                        if !probes.isEmpty { Hairline() }
                        ForEach(probes, id: \.domain) { p in
                            Toggle(isOn: Binding(get: { p.enabled }, set: { _ in store.toggle(category: i, domain: p.domain) })) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(p.domain).font(.subheadline)
                                    if let state = store.sites[p.domain] {
                                        Text(state).font(.footnote).foregroundColor(palette.onSurfaceVariant)
                                    }
                                }
                            }
                            .padding(.leading, 16)
                            .disabled(!c.enabled)
                        }
                    }
                }
            }
            .disabled(store.scanning)
            if finish == nil && tunnel.mode == .proxy {
                ProxyHelp()
            }
        }
    }
}

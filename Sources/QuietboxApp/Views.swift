import SwiftUI
import UIKit

/// Title, the last error and the content, scrollable.
private struct Screen<Content: View>: View {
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
            .foregroundColor(Palette.onSurface)
            .padding(Metrics.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.surface.ignoresSafeArea())
    }
}

private enum CardTone {
    case normal, high, active, error

    var background: Color {
        switch self {
        case .normal: return Palette.surfaceContainer
        case .high: return Palette.surfaceContainerHigh
        case .active: return Palette.primaryContainer
        case .error: return Palette.errorContainer
        }
    }

    var foreground: Color {
        switch self {
        case .normal, .high: return Palette.onSurface
        case .active: return Palette.onPrimaryContainer
        case .error: return Palette.onErrorContainer
        }
    }
}

private struct Card<Content: View>: View {
    var tone = CardTone.normal
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .foregroundColor(tone.foreground)
            .background(tone.background)
            .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }
}

private struct Hairline: View {
    var body: some View {
        Palette.outlineVariant.frame(height: 1).accessibilityHidden(true)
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
    let title: String
    var icon: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) { ButtonLabel(title: title, icon: icon) }
            .buttonStyle(CapsuleButtonStyle(background: Palette.primary, foreground: Palette.onPrimary, fullWidth: true))
    }
}

private struct TonalButton: View {
    let title: String
    var icon: String?
    var background = Palette.secondaryContainer
    var foreground = Palette.onSecondaryContainer
    let action: () -> Void

    var body: some View {
        Button(action: action) { ButtonLabel(title: title, icon: icon) }
            .buttonStyle(CapsuleButtonStyle(background: background, foreground: foreground))
    }
}

private struct TextButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action).buttonStyle(CapsuleButtonStyle(foreground: Palette.primary))
    }
}

private struct Badge: View {
    let text: String
    var background = Palette.secondaryContainer
    var foreground = Palette.onSecondaryContainer

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundColor(foreground)
            .background(background)
            .clipShape(Capsule())
            // a long text beside it wraps first
            .layoutPriority(1)
    }
}

private struct Field: View {
    var label: String?
    let placeholder: String
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.fieldRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            if let label {
                Text(label).font(.subheadline).foregroundColor(Palette.onSurfaceVariant).accessibilityHidden(true)
            }
            TextField(label ?? placeholder, text: $text, prompt: Text(placeholder).foregroundColor(Palette.onSurfaceVariant.opacity(0.7)))
                .focused($focused)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .foregroundColor(Palette.onSurface)
                .padding(14)
                .background(Palette.surfaceContainerHigh, in: shape)
                .overlay(shape.strokeBorder(focused ? Palette.primary : Palette.outlineVariant))
                // the padding is not part of the text field
                .contentShape(shape)
                .onTapGesture { focused = true }
        }
    }
}

private struct InfoRow<Value: View>: View {
    let label: String
    @ViewBuilder var value: Value

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label).foregroundColor(Palette.onSurfaceVariant)
            Spacer(minLength: 0)
            value.multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct TechnicalDetails: View {
    let lines: [String]

    var body: some View {
        DisclosureGroup("Teknik detaylar") {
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
    let icon: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(Palette.primary)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.medium))
                Text(text).font(.subheadline).foregroundColor(Palette.onSurfaceVariant)
            }
        }
    }
}

private let silentAudioNote = "Arka planda açık kalabilmek için quietbox sessiz ses çalar. Uygulamayı kapatırsanız proxy durur."

/// One line while the proxy is stopped; the address comes to the front once it runs.
private struct ProxyHelp: View {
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
                                text: "SOCKS5 sunucusu olarak ekleyin. Yalnızca açmak istediğiniz alan adlarını proxy'ye yönlendirin, gerisi DIRECT olsun. Genel (global) yönlendirme döngüye girebilir.")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)
                }
                .font(.subheadline)
            }
            if tunnel.running {
                Text(silentAudioNote)
                    .font(.footnote)
                    .foregroundColor(Palette.onSurfaceVariant)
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
                .background(Palette.surfaceContainerHighest)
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
                    .foregroundColor(tunnel.running ? Palette.onPrimary : Palette.onSecondaryContainer)
                    .background(tunnel.running ? Palette.primary : Palette.secondaryContainer)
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
                        Text("En iyi stratejiyi bulmak için Kurulum sekmesini kullanın.").font(.footnote)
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
                    .foregroundColor(Palette.onSurfaceVariant)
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
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(selected ? Palette.primary : Palette.onSurfaceVariant)
                    .frame(width: 28, alignment: .leading)
                    .accessibilityHidden(true)
                Text(s.name)
                Badge(text: s.protocol, background: Palette.surfaceContainerHighest, foreground: Palette.onSurfaceVariant)
                Spacer(minLength: 0)
                if s.best { Badge(text: "En iyi") }
                if s.poisoned { Badge(text: "Müdahale", background: Palette.errorContainer, foreground: Palette.onErrorContainer) }
                if s.measured {
                    Text(s.ms.map { "\($0) ms" } ?? "Yanıt yok")
                        .font(.footnote.monospacedDigit())
                        .foregroundColor(Palette.onSurfaceVariant)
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
    @EnvironmentObject var store: Store
    @State private var name = ""
    @State private var strategy = ""
    @State private var deleting = ""
    @State private var confirmingDelete = false

    var body: some View {
        Screen(title: "Stratejiler") {
            Text("Etkin profil, stratejisini tüm sitelere veya yalnızca kendi alan adlarına uygular.")
            ForEach(store.config?.profiles ?? [], id: \.name) { p in
                let active = store.config?.active == p.name
                Card(tone: active ? .active : .normal) {
                    HStack {
                        Text(shownProfile(p.name)).font(.headline)
                        Spacer()
                        if active { Badge(text: "Etkin", background: Palette.primary, foreground: Palette.onPrimary) }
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
                Field(label: "Strateji", placeholder: "--split-pos=1,midsld", text: $strategy)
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
    @EnvironmentObject var tunnel: TunnelManager
    @State private var port = ""

    private var validPort: UInt16? { UInt16(port).flatMap { $0 >= 1024 ? $0 : nil } }

    var body: some View {
        Screen(title: "Ayarlar") {
            Card {
                Text("Mod").font(.headline)
                Text(tunnel.mode == .tunnel ? "Sistem tüneli (ücretli Apple Developer hesabı)" : "Yerel SOCKS5 / HTTP proxy")
            }
            Card {
                Text("Proxy portu").font(.headline)
                Text("Yerel proxy'nin bağlantıları dinlediği port. Değiştirirseniz proxy'yi kullanan uygulamalarda da güncelleyin.")
                    .font(.footnote)
                    .foregroundColor(Palette.onSurfaceVariant)
                Field(placeholder: String(tunnel.port), text: $port)
                    .keyboardType(.numberPad)
                Text("1024–65535 arasında bir sayı girin.")
                    .font(.footnote)
                    .foregroundColor(port.isEmpty || validPort != nil ? Palette.onSurfaceVariant : Palette.error)
                TonalButton(title: "Uygula") {
                    guard let p = validPort else { return }
                    tunnel.port = p
                    port = ""
                    Task { await tunnel.restart() }
                }
                .disabled(validPort == nil)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            Card {
                Text("Hakkında").font(.headline)
                InfoRow(label: "Uygulama") { Text("quietbox") }
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    InfoRow(label: "Sürüm") { Text(version) }
                }
                if tunnel.mode == .proxy {
                    Text(silentAudioNote).font(.footnote).foregroundColor(Palette.onSurfaceVariant)
                }
            }
        }
    }
}

struct SetupView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var tunnel: TunnelManager

    var body: some View {
        Screen(title: "Kurulum") {
            Text("Bağlantınızda nelerin engellendiğini ve bunların nasıl açılacağını bulur. Başlamadan önce diğer VPN'leri kapatın ve bitene kadar uygulamada kalın.")
            if store.scanning {
                Card {
                    Text(store.step)
                    ProgressView(value: store.progress).tint(Palette.primary)
                    TextButton(title: "Vazgeç") { store.cancelScan() }
                }
            } else {
                PrimaryButton(title: "Başlat") { store.scan() }
            }
            if let result = store.result {
                Card(tone: .active) { Text(result) }
            }
            Text("Test edilecek siteler").font(.headline)
            ForEach(Array((store.config?.categories ?? []).enumerated()), id: \.offset) { i, c in
                Card {
                    Toggle(shownCategory(c.name), isOn: Binding(get: { c.enabled }, set: { _ in store.toggle(category: i) }))
                        .font(.headline)
                    if !c.probes.isEmpty { Hairline() }
                    ForEach(c.probes, id: \.domain) { p in
                        Toggle(isOn: Binding(get: { p.enabled }, set: { _ in store.toggle(category: i, domain: p.domain) })) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(p.domain).font(.subheadline)
                                if let state = store.sites[p.domain] {
                                    Text(state).font(.footnote).foregroundColor(Palette.onSurfaceVariant)
                                }
                            }
                        }
                        .padding(.leading, 16)
                        .disabled(!c.enabled)
                    }
                }
            }
            .disabled(store.scanning)
            if tunnel.mode == .proxy {
                ProxyHelp()
            }
        }
    }
}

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
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .foregroundColor(tone.foreground)
            .background(tone.background)
            .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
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
    let action: () -> Void

    var body: some View {
        Button(action: action) { ButtonLabel(title: title, icon: icon) }
            .buttonStyle(CapsuleButtonStyle(background: Palette.secondaryContainer, foreground: Palette.onSecondaryContainer))
    }
}

private struct TextButton: View {
    let title: String
    var color = Palette.primary
    let action: () -> Void

    var body: some View {
        Button(title, action: action).buttonStyle(CapsuleButtonStyle(foreground: color))
    }
}

private struct Badge: View {
    let text: String
    var background = Palette.secondaryContainer
    var foreground = Palette.onSecondaryContainer

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundColor(foreground)
            .background(background)
            .clipShape(Capsule())
    }
}

private struct Field: View {
    let placeholder: String
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.fieldRadius, style: .continuous)
        TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundColor(Palette.onSurfaceVariant.opacity(0.7)))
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
    let strategy: String

    var body: some View {
        DisclosureGroup("Teknik detaylar") {
            Text(strategy)
                .font(.footnote.monospaced())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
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

private struct ProxyHelp: View {
    let port: UInt16
    @State private var copied = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Card {
                Text("Yerel proxy").font(.headline)
                if typeSize.isAccessibilitySize {
                    address
                    copyButton
                } else {
                    HStack(spacing: 8) { address; copyButton }
                }
                HelpRow(icon: "wifi", title: "Wi-Fi Proxy",
                        text: "Ayarlar › Wi-Fi › ağınız › HTTP Proxy › Elle\nSunucu: 127.0.0.1, port: \(String(port))")
                HelpRow(icon: "arrow.triangle.branch", title: "Potatso / Shadowrocket",
                        text: "SOCKS5 sunucusu olarak ekleyin. Yalnızca açmak istediğiniz alan adlarını proxy'ye yönlendirin, gerisi DIRECT olsun. Genel (global) yönlendirme döngüye girebilir.")
            }
            Text("Arka planda açık kalabilmek için quietbox sessiz ses çalar. Uygulamayı kapatırsanız proxy durur.")
                .font(.footnote)
                .foregroundColor(Palette.onSurfaceVariant)
                .padding(.horizontal, 16)
        }
    }

    private var address: some View {
        Text("127.0.0.1:\(String(port))")
            .font(.footnote.monospaced())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Palette.surfaceContainerHighest)
            .clipShape(RoundedRectangle(cornerRadius: Metrics.fieldRadius, style: .continuous))
    }

    private var copyButton: some View {
        TonalButton(title: copied ? "Kopyalandı" : "Adresi kopyala", icon: copied ? "checkmark" : "doc.on.doc") {
            UIPasteboard.general.string = "socks5://127.0.0.1:\(port)"
            copied = true
        }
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
                    InfoRow(label: "DNS sunucusu") { Text(c.dns_server) }
                    if let profile {
                        InfoRow(label: "Kapsanan alan adları") {
                            if profile.domains.isEmpty { Badge(text: "Tüm siteler") } else { Text(String(profile.domains.count)) }
                        }
                        TechnicalDetails(strategy: profile.strategy)
                    } else {
                        Text("En iyi stratejiyi bulmak için Kurulum sekmesini kullanın.").font(.footnote)
                    }
                }
            }
            if tunnel.mode == .proxy {
                ProxyHelp(port: tunnel.port)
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
            ForEach(store.servers) { s in
                let selected = store.config?.dns_server == s.spec
                Button { store.edit { $0.dns_server = s.spec } } label: {
                    Card(tone: selected ? .active : .normal) {
                        HStack {
                            Text("\(s.name) · \(s.protocol)")
                            Spacer()
                            if s.best { Badge(text: "En iyi") }
                            if s.poisoned { Badge(text: "Müdahale", background: Palette.errorContainer, foreground: Palette.onErrorContainer) }
                            if s.measured { Text(s.ms.map { "\($0) ms" } ?? "Yanıt yok") }
                        }
                    }
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Text("Özel sunucu").font(.headline)
            Field(placeholder: "https://…, tls://… veya IP", text: $custom)
            TonalButton(title: "Ekle", icon: "plus") {
                let spec = custom.trimmingCharacters(in: .whitespaces)
                if store.edit({ if !$0.dns_custom.contains(spec) { $0.dns_custom.append(spec) } }) {
                    custom = ""
                    store.loadServers()
                }
            }
            .disabled(custom.isEmpty)
        }
    }
}

struct StrategiesView: View {
    @EnvironmentObject var store: Store
    @State private var name = ""
    @State private var strategy = ""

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
                    TechnicalDetails(strategy: p.strategy)
                    HStack(spacing: 8) {
                        if !active {
                            TonalButton(title: "Kullan") { store.edit { $0.active = p.name } }
                        }
                        TextButton(title: "Sil", color: Palette.error) {
                            store.edit { c in c.profiles.removeAll { $0.name == p.name } }
                        }
                    }
                }
            }
            Text("Yeni profil").font(.headline)
            Field(placeholder: "Profil adı", text: $name)
            Field(placeholder: "--split-pos=1,midsld", text: $strategy)
            TonalButton(title: "Kaydet") { add() }
                .disabled(name.isEmpty || strategy.isEmpty)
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

    var body: some View {
        Screen(title: "Ayarlar") {
            Card {
                Text("Mod").font(.headline)
                Text(tunnel.mode == .tunnel ? "Sistem tüneli (ücretli Apple Developer hesabı)" : "Yerel SOCKS5 / HTTP proxy")
            }
            Text("Proxy portu (1024–65535)").font(.headline)
            Field(placeholder: String(tunnel.port), text: $port)
                .keyboardType(.numberPad)
            TonalButton(title: "Uygula") {
                guard let p = UInt16(port), p >= 1024 else { return }
                tunnel.port = p
                port = ""
                Task { await tunnel.restart() }
            }
            .disabled((UInt16(port) ?? 0) < 1024)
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
            if tunnel.mode == .proxy {
                ProxyHelp(port: tunnel.port)
            }
            Text("Test edilecek siteler").font(.headline)
            ForEach(Array((store.config?.categories ?? []).enumerated()), id: \.offset) { i, c in
                Card {
                    Toggle(shownCategory(c.name), isOn: Binding(get: { c.enabled }, set: { _ in store.toggle(category: i) }))
                        .font(.headline)
                    ForEach(c.probes, id: \.domain) { p in
                        Toggle(isOn: Binding(get: { p.enabled }, set: { _ in store.toggle(category: i, domain: p.domain) })) {
                            Text(p.domain)
                            if let state = store.sites[p.domain] {
                                Text(state).font(.footnote)
                            }
                        }
                        .disabled(!c.enabled)
                    }
                }
            }
            .disabled(store.scanning)
        }
    }
}

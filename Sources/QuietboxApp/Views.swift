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
                    Text(error).foregroundColor(.red)
                }
                content
            }
            .foregroundColor(Palette.onSurface)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.surface.ignoresSafeArea())
    }
}

private struct Card<Content: View>: View {
    var active = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .foregroundColor(active ? Palette.onPrimaryContainer : Palette.onSurface)
            .background(active ? Palette.primaryContainer : Palette.surfaceContainer)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct PrimaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundColor(Palette.onPrimary)
                .background(Palette.primary)
                .clipShape(Capsule())
        }
    }
}

private struct Field: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.roundedBorder)
            .autocapitalization(.none)
            .disableAutocorrection(true)
    }
}

private struct ProxyHelp: View {
    let port: UInt16
    @State private var copied = false

    var body: some View {
        Card {
            Text("Yerel proxy: 127.0.0.1:\(String(port))").font(.headline)
            Text("Wi-Fi için: Ayarlar › Wi-Fi › ağınız › HTTP Proxy › Elle. Sunucu 127.0.0.1, port \(String(port)).")
            Text("Potatso / Shadowrocket için SOCKS5 sunucusu ekleyin. Genel (global) yönlendirme döngüye girebilir: yalnızca açmak istediğiniz alan adlarını proxy'ye yönlendirin, gerisi DIRECT olsun.")
            Button(copied ? "Kopyalandı" : "socks5://127.0.0.1:\(String(port)) kopyala") {
                UIPasteboard.general.string = "socks5://127.0.0.1:\(port)"
                copied = true
            }
            Text("Arka planda açık kalabilmek için quietbox sessiz ses çalar. Uygulamayı kapatırsanız proxy durur.")
                .font(.footnote)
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
        Card(active: tunnel.running) {
            Text(tunnel.running ? "Aktif" : "Kapalı").font(.title2.weight(.medium))
            Text(!tunnel.running ? "Açmak için düğmeye basın"
                 : tunnel.mode == .tunnel ? "Sistem tüneli çalışıyor" : "Proxy 127.0.0.1:\(String(tunnel.port))")
            if let message = tunnel.message {
                Text(message).font(.footnote)
            }
        }
    }

    private var button: some View {
        PrimaryButton(title: tunnel.running ? "Kapat" : "Aç") {
            if tunnel.running { tunnel.stop() } else { Task { await tunnel.start() } }
        }
    }

    private var details: some View {
        VStack(spacing: 16) {
            if let c = store.config {
                Card {
                    let profile = c.profiles.first { $0.name == c.active }
                    Text("Etkin profil: \(profile.map { shownProfile($0.name) } ?? "Yok")")
                    Text("DNS sunucusu: \(c.dns_server)")
                    if let profile {
                        Text("Kapsanan alan adları: \(profile.domains.isEmpty ? "Tüm siteler" : String(profile.domains.count))")
                        Text(profile.strategy).font(.footnote.monospaced())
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
                    Card(active: selected) {
                        HStack {
                            Text("\(s.name) · \(s.protocol)")
                            Spacer()
                            if s.best { Text("En iyi").font(.footnote.bold()) }
                            if s.poisoned { Text("Müdahale").font(.footnote.bold()).foregroundColor(.red) }
                            if s.measured { Text(s.ms.map { "\($0) ms" } ?? "Yanıt yok") }
                        }
                    }
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Text("Özel sunucu").font(.headline)
            Field(placeholder: "https://…, tls://… veya IP", text: $custom)
            Button("Ekle") {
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
                Card(active: active) {
                    Text(shownProfile(p.name)).font(.headline)
                    Text(p.strategy).font(.footnote.monospaced())
                    Text(p.domains.isEmpty ? "Tüm siteler" : "\(p.domains.count) alan adı")
                    HStack(spacing: 24) {
                        if active {
                            Text("Etkin").bold()
                        } else {
                            Button("Kullan") { store.edit { $0.active = p.name } }
                        }
                        Button("Sil") {
                            store.edit { c in c.profiles.removeAll { $0.name == p.name } }
                        }
                        .foregroundColor(.red)
                    }
                }
            }
            Text("Yeni profil").font(.headline)
            Field(placeholder: "Profil adı", text: $name)
            Field(placeholder: "--split-pos=1,midsld", text: $strategy)
            Button("Kaydet") { add() }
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
            Button("Uygula") {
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
                ProgressView(value: store.progress)
                Text(store.step)
                Button("Vazgeç") { store.cancelScan() }
            } else {
                PrimaryButton(title: "Başlat") { store.scan() }
            }
            if let result = store.result {
                Card(active: true) { Text(result) }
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

import Foundation
import QuietboxFFI
import QuietboxShared

struct Config: Codable {
    struct Probe: Codable { var domain: String; var enabled: Bool }
    struct Category: Codable { var name: String; var enabled: Bool; var probes: [Probe] }
    struct Profile: Codable { var name: String; var strategy: String; var domains: [String] }
    var enabled: Bool
    var dns_server: String
    var dns_custom: [String]
    var udp_ttl: Int
    var accent: String
    var theme: String
    var active: String
    var categories: [Category]
    var profiles: [Profile]
}

struct DNSServer: Decodable, Identifiable {
    var spec: String
    var name: String
    var `protocol`: String
    var ms: Int?
    var measured: Bool
    var poisoned: Bool
    var best: Bool
    var id: String { spec }
}

struct ScanResult: Decodable {
    var blocked: Int
    var opened: Int
    var unfixable: Int
    var strategy: String?
    var udpBlocked: [String]
    var ipBlocked: [String]

    enum CodingKeys: String, CodingKey {
        case blocked, opened, unfixable, strategy
        case udpBlocked = "udp_blocked"
        case ipBlocked = "ip_blocked"
    }
}

private struct ScanEvent: Decodable {
    var type: String
    var domain: String?
    var state: String?
    var index: Int?
    var total: Int?
}

private struct Reply<T: Decodable>: Decodable {
    var ok: T?
    var error: String?
}

private func decode<T: Decodable>(_ json: String?) -> Result<T, Failure> {
    guard let json, let reply = try? JSONDecoder().decode(Reply<T>.self, from: Data(json.utf8)) else {
        return .failure(Failure(message: tr("Beklenmeyen yanıt.", "Unexpected answer.", "Неожиданный ответ.")))
    }
    if let ok = reply.ok { return .success(ok) }
    return .failure(Failure(message: reply.error ?? tr("Beklenmeyen yanıt.", "Unexpected answer.", "Неожиданный ответ.")))
}

struct Failure: Error { var message: String }

/// The scan reports on its own thread; `ctx` is the Store.
private func scanCallback(_ ctx: UnsafeMutableRawPointer?, _ json: UnsafePointer<CChar>?) {
    guard let ctx, let json else { return }
    let store = Unmanaged<Store>.fromOpaque(ctx).takeUnretainedValue()
    let data = Data(String(cString: json).utf8)
    DispatchQueue.main.async { store.scanEvent(data) }
}

/// "Automatic" is what the configuration stores, this what the user sees.
private let automatic = tr("Otomatik", "Automatic", "Авто")
func shownProfile(_ name: String) -> String { name == "Automatic" ? automatic : name }
func storedProfile(_ name: String) -> String { name == automatic ? "Automatic" : name }

/// For the codes of `state` in the FFI.
func shownState(_ code: String) -> String {
    switch code {
    case "ok": return tr("Erişilebilir", "Reachable", "Доступен")
    case "blocked": return tr("Engelli", "Blocked", "Заблокирован")
    case "dns": return tr("DNS yanıtı yok", "No DNS answer", "Нет ответа DNS")
    default: return tr("IP engelli", "IP blocked", "Блокировка по IP")
    }
}

func shownCategory(_ name: String) -> String {
    switch name {
    case "Gaming & Community": return tr("Oyun ve Topluluk", "Gaming & Community", "Игры и сообщества")
    case "Developer, Links & Hosting": return tr("Yazılım ve Bağlantı", "Developer, Links & Hosting", "Разработка и ссылки")
    case "eSIM Stores", "eSIM stores": return tr("eSIM Mağazaları", "eSIM Stores", "Магазины eSIM")
    case "Radio, Audio & Media": return tr("Radyo, Ses ve Medya", "Radio, Audio & Media", "Радио, аудио и медиа")
    case "Sports & Tickets": return tr("Spor ve Bilet", "Sports & Tickets", "Спорт и билеты")
    case "News & Reference": return tr("Haber ve Kaynak", "News & Reference", "Новости и справка")
    case "Custom sites": return tr("Özel Siteler", "Custom sites", "Свои сайты")
    default: return name
    }
}

/// What the snackbar says. With `undo` it offers to take the change back.
struct Notice {
    var text: String
    var undo: (() -> Void)?
}

enum SetupPhase: Int { case idle, dns, sites, strategies, done }

struct SetupResult {
    var text: String
    var strategy: String?
}

/// The configuration and the two long jobs, DNS benchmark and setup. Used on the main thread.
final class Store: ObservableObject {
    @Published var config: Config?
    @Published var notice: Notice?
    @Published var servers: [DNSServer] = []
    @Published var measuring = false
    @Published var phase = SetupPhase.idle
    @Published var progress = 0.0
    @Published var trying = ""
    @Published var sites: [String: String] = [:]
    @Published var result: SetupResult?
    /// Changes when something the proxy uses did.
    @Published var revision = 0

    var scanning: Bool { phase != .idle && phase != .done }

    let path = Shared.configPath

    init() {
        reload()
        loadServers()
    }

    func reload() {
        switch decode(qbTake(qb_config_load(path))) as Result<Config, Failure> {
        case .success(let c): config = c
        case .failure(let f): notice = Notice(text: f.message)
        }
    }

    /// Saves an edited copy. False, with `notice` set, if it was refused.
    @discardableResult
    func edit(_ change: (inout Config) -> Void) -> Bool {
        guard var c = config else { return false }
        change(&c)
        guard let data = try? JSONEncoder().encode(c) else { return false }
        return finish(qbTake(qb_config_save(path, String(decoding: data, as: UTF8.self))))
    }

    func toggle(category: Int, domain: String? = nil) {
        _ = finish(qbTake(qb_toggle(path, UInt32(category), domain)))
    }

    func add(site: String) -> Bool { finish(qbTake(qb_add_site(path, site))) }
    func remove(site: String) { _ = finish(qbTake(qb_remove_site(path, site))) }

    func delete(profile name: String) {
        guard let c = config, let i = c.profiles.firstIndex(where: { $0.name == name }) else { return }
        let old = c.profiles[i]
        guard edit({ $0.profiles.remove(at: i) }) else { return }
        notice = Notice(text: tr("\"\(shownProfile(name))\" profili silindi.", "Deleted the profile \"\(shownProfile(name))\".", "Профиль «\(shownProfile(name))» удалён.")) { [weak self] in
            self?.edit { now in
                now.profiles.insert(old, at: min(i, now.profiles.count))
                now.active = c.active
            }
        }
    }

    private func finish(_ message: String?) -> Bool {
        notice = message.map { Notice(text: $0) }
        if message != nil { return false }
        let before = proxyInputs
        reload()
        if proxyInputs != before { revision += 1 }
        return true
    }

    private var proxyInputs: [String] {
        guard let c = config else { return [] }
        let p = c.profiles.first { $0.name == c.active }
        return [c.dns_server, p?.strategy ?? ""] + (p?.domains ?? [])
    }

    func loadServers(measure: Bool = false) {
        if measuring { return }
        measuring = measure
        let path = self.path
        let work = { decode(qbTake(qb_dns(path, measure ? 1 : 0))) as Result<[DNSServer], Failure> }
        DispatchQueue.global(qos: .userInitiated).async {
            let r = work()
            DispatchQueue.main.async {
                self.measuring = false
                switch r {
                case .success(let s): self.servers = s
                case .failure(let f): self.notice = Notice(text: f.message)
                }
            }
        }
    }

    func scan() {
        if scanning { return }
        phase = .dns
        progress = 0
        trying = ""
        sites = [:]
        result = nil
        notice = nil
        let path = self.path
        // the app keeps the store for as long as it runs
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        DispatchQueue.global(qos: .userInitiated).async {
            let r: Result<ScanResult, Failure> = decode(qbTake(qb_blockcheck(path, scanCallback, ctx)))
            DispatchQueue.main.async { self.scanDone(r) }
        }
    }

    /// Forgets the last result, so that the setup starts from its first step.
    func resetSetup() {
        if phase == .done { phase = .idle }
    }

    func cancelScan() { qb_blockcheck_cancel() }

    fileprivate func scanEvent(_ data: Data) {
        guard let e = try? JSONDecoder().decode(ScanEvent.self, from: data) else { return }
        if let domain = e.domain {
            sites[domain] = e.state
            if phase == .dns { phase = .sites }
        } else if e.type == "trying", let i = e.index, let n = e.total, n > 0 {
            progress = Double(i) / Double(n)
            phase = .strategies
            trying = tr("Strateji deneniyor: \(i + 1) / \(n)", "Trying strategy: \(i + 1) / \(n)", "Проверка стратегии: \(i + 1) / \(n)")
        }
    }

    private func scanDone(_ r: Result<ScanResult, Failure>) {
        switch r {
        case .failure(let f):
            phase = .idle
            notice = Notice(text: f.message)
        case .success(let r):
            var text: String
            if r.strategy != nil {
                text = tr("Açılan engelli site: \(r.opened) / \(r.blocked). \"\(automatic)\" profili olarak kaydedildi.",
                          "Blocked sites opened: \(r.opened) / \(r.blocked). Saved as the profile \"\(automatic)\".",
                          "Открыто заблокированных сайтов: \(r.opened) / \(r.blocked). Сохранено как профиль «\(automatic)».")
            } else if r.blocked == 0 {
                text = tr("Paket incelemesiyle engellenen site yok, bu yüzden yalnızca DNS değiştirildi.",
                          "No site is blocked by packet inspection, so only the DNS was changed.",
                          "Нет сайтов, заблокированных анализом пакетов, поэтому изменён только DNS.")
            } else {
                text = tr("\(r.blocked) engelli sitenin hiçbiri açılamadı. Yalnızca DNS değiştirildi.",
                          "Blocked sites opened: 0 / \(r.blocked). Only the DNS was changed.",
                          "Открыто заблокированных сайтов: 0 / \(r.blocked). Изменён только DNS.")
            }
            if r.unfixable > 0 {
                text += "\n" + tr("\(r.unfixable) siteye DNS veya IP engeli yüzünden ulaşılamadı. Stratejiler bunu çözemez.",
                                  "Sites unreachable because of a DNS or IP block: \(r.unfixable). Strategies cannot fix this.",
                                  "Сайты, недоступные из-за блокировки DNS или IP: \(r.unfixable). Стратегии здесь не помогут.")
            }
            if !r.ipBlocked.isEmpty {
                text += "\n" + tr("IP engeli olan siteler kapatıldı, bir sonraki kurulumda denenmeyecek:",
                                  "Sites blocked by IP were turned off and will not be tested in the next setup:",
                                  "Сайты, заблокированные по IP, отключены и не будут проверяться при следующей настройке:")
                    + " " + r.ipBlocked.joined(separator: ", ")
            }
            if !r.udpBlocked.isEmpty {
                let names = r.udpBlocked.joined(separator: ", ")
                text += "\n" + tr("\(names) için UDP sunucularına ulaşılamadı. Siteler açılsa bile oyunlar ve sesli sohbet çalışmayabilir.",
                                  "Could not reach the UDP servers of \(names). Games and voice chat may not work even if the sites open.",
                                  "UDP-серверы недоступны: \(names). Игры и голосовой чат могут не работать, даже если сайты открываются.")
            }
            phase = .done
            result = SetupResult(text: text, strategy: r.strategy)
            reload()
            loadServers()
            revision += 1
        }
    }
}

//! C interface to quietbox-core and quietbox-common, declared for Swift in `include/quietbox_ffi.h`.
mod turkish;
mod udp;

use blockcheck::{Event, ProxyRunner, Report, Status};
use core_engine::{
    config::Profile,
    engine::{Engine, Verdict},
    net,
    proxy,
    strategy::Kind,
};
use dns_resolver::{BenchResult, Protocol, Server};
use quietbox_common::{Config, clean_domain};
use serde_json::{Value, json};
use std::{
    ffi::{CStr, CString, c_char, c_void},
    net::TcpListener,
    num::NonZeroU32,
    path::Path,
    ptr,
    sync::{Arc, Mutex},
    time::Instant,
};
use tokio::{runtime::Runtime, sync::oneshot};

/// The profile the setup makes; the app shows it as "Otomatik".
const SCAN_PROFILE: &str = "Automatic";
/// Used by the proxy until the setup has found something better.
const DEFAULT_STRATEGY: &str = "--split-pos=2";
/// The server of the first never answers a ClientHello in two TLS records, which may be all that gets past the DPI.
/// The CDN behind the second takes it, and has a certificate for both.
const ARKADIUM: [&str; 2] = ["arkadium.com", "www.arkadium.com"];

pub type StatusCallback = extern "C" fn(ctx: *mut c_void, running: i32, message: *const c_char);
pub type EventCallback = extern "C" fn(ctx: *mut c_void, json: *const c_char);
pub type PacketCallback = extern "C" fn(ctx: *mut c_void, data: *const u8, len: usize);

type Res<T> = Result<T, String>;

struct Proxy {
    _runtime: Runtime,
    callback: Option<StatusCallback>,
    ctx: usize,
}

static PROXY: Mutex<Option<Proxy>> = Mutex::new(None);
static SCAN: Mutex<Option<oneshot::Sender<()>>> = Mutex::new(None);
// every load-modify-save of the file holds this
static CONFIG: Mutex<()> = Mutex::new(());

/// # Safety
/// `p` is NULL or a NUL-terminated string that outlives the returned reference.
unsafe fn text<'a>(p: *const c_char) -> Res<&'a str> {
    if p.is_null() {
        return Err("missing argument".into());
    }
    unsafe { CStr::from_ptr(p) }.to_str().map_err(|_| "argument is not UTF-8".into())
}

fn give(s: String) -> *mut c_char {
    CString::new(s.replace('\0', "")).unwrap_or_default().into_raw()
}

fn reply(r: Res<Value>) -> *mut c_char {
    give(match r {
        Ok(v) => json!({ "ok": v }),
        Err(e) => json!({ "error": e }),
    }.to_string())
}

fn status(r: Res<()>) -> *mut c_char {
    r.map_or_else(give, |()| ptr::null_mut())
}

fn load(path: &str) -> Res<Config> {
    Config::load(Path::new(path)).map_err(|e| format!("Ayarlar okunamadı: {}", turkish::error(e)))
}

fn save(config: &Config, path: &str) -> Res<()> {
    config.save(Path::new(path)).map_err(|e| format!("Ayarlar kaydedilemedi: {}", turkish::error(e)))
}

fn runtime() -> Res<Runtime> {
    tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build().map_err(turkish::error)
}

/// # Safety
/// `s` is NULL or a string returned by this library, not freed before.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_string_free(s: *mut c_char) {
    if !s.is_null() {
        drop(unsafe { CString::from_raw(s) });
    }
}

/// # Safety
/// `path` is a NUL-terminated string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_config_load(path: *const c_char) -> *mut c_char {
    reply(unsafe { text(path) }.and_then(load).and_then(|c| serde_json::to_value(c).map_err(|e| e.to_string())))
}

/// # Safety
/// Both arguments are NUL-terminated strings.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_config_save(path: *const c_char, config: *const c_char) -> *mut c_char {
    status((|| {
        let (path, json) = unsafe { (text(path)?, text(config)?) };
        let config: Config = serde_json::from_str(json).map_err(|e| {
            let e = e.to_string();
            turkish::error(e.split(" at line ").next().unwrap_or(&e))
        })?;
        if config.profiles.iter().any(|p| matches!(p.strategy.kind, Kind::Packet(_))) {
            return Err("iOS'ta --split-pos ve --tlsrec seçeneklerini kullanın.".into());
        }
        for spec in config.dns_custom.iter().chain([&config.dns_server]) {
            spec.parse::<Server>().map_err(turkish::error)?;
        }
        let _lock = CONFIG.lock().unwrap();
        save(&config, path)
    })())
}

/// Toggles the site `domain`, or the category `category` if `domain` is NULL.
///
/// # Safety
/// `path` is a NUL-terminated string, `domain` is one or NULL.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_toggle(path: *const c_char, category: u32, domain: *const c_char) -> *mut c_char {
    status((|| {
        let path = unsafe { text(path)? };
        let _lock = CONFIG.lock().unwrap();
        let mut config = load(path)?;
        if domain.is_null() {
            config.toggle_category(category as usize);
        } else {
            config.toggle_probe(unsafe { text(domain)? });
        }
        save(&config, path)
    })())
}

/// Adds a site of the user's own.
///
/// # Safety
/// Both arguments are NUL-terminated strings.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_add_site(path: *const c_char, site: *const c_char) -> *mut c_char {
    status((|| {
        let (path, site) = unsafe { (text(path)?, text(site)?) };
        let domain = clean_domain(site).ok_or(format!("'{site}' geçerli bir alan adı değil."))?;
        let _lock = CONFIG.lock().unwrap();
        let mut config = load(path)?;
        if !config.add_probe(domain.clone()) {
            return Err(format!("{domain} zaten listede."));
        }
        save(&config, path)
    })())
}

/// Removes a site added with `qb_add_site`; the built-in ones stay.
///
/// # Safety
/// Both arguments are NUL-terminated strings.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_remove_site(path: *const c_char, domain: *const c_char) -> *mut c_char {
    status((|| {
        let (path, domain) = unsafe { (text(path)?, text(domain)?) };
        let _lock = CONFIG.lock().unwrap();
        let mut config = load(path)?;
        config.remove_probe(domain);
        save(&config, path)
    })())
}

/// `host`, or `to` if it is `from`.
fn swap(host: String, from: &str, to: &str) -> String {
    if host.eq_ignore_ascii_case(from) { to.into() } else { host }
}

fn specs(c: &Config) -> Vec<String> {
    let mut v = dns_resolver::preset_specs();
    v.extend(c.dns_custom.iter().cloned());
    v
}

fn servers(c: &Config) -> Vec<Arc<Server>> {
    specs(c).iter().filter_map(|s| s.parse().ok().map(Arc::new)).collect()
}

fn protocol(p: Protocol) -> &'static str {
    match p {
        Protocol::DoH => "DoH",
        Protocol::DoT => "DoT",
        Protocol::Plain => "DNS",
    }
}

/// The DNS servers, with latencies if `measure` is not 0. Blocks while measuring.
///
/// # Safety
/// `path` is a NUL-terminated string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_dns(path: *const c_char, measure: i32) -> *mut c_char {
    reply((|| {
        let config = load(unsafe { text(path)? })?;
        let results = if measure != 0 {
            runtime()?.block_on(dns_resolver::benchmark(servers(&config), &config.probe_domains()))
        } else {
            servers(&config)
                .iter()
                .map(|s| BenchResult { spec: s.spec().into(), name: s.name().into(), protocol: s.protocol(), latency: None, poisoned: false })
                .collect()
        };
        let best = dns_resolver::recommend(&results).map(|r| r.spec.clone());
        Ok(results
            .iter()
            .map(|r| json!({
                "spec": r.spec,
                "name": r.name,
                "protocol": protocol(r.protocol),
                "ms": r.latency.map(|l| l.as_millis() as u64),
                "measured": measure != 0,
                "poisoned": r.poisoned,
                "best": Some(&r.spec) == best.as_ref(),
            }))
            .collect())
    })())
}

fn state(s: Status) -> &'static str {
    match s {
        Status::Ok => "Erişilebilir",
        _ if s.is_dpi() => "Engelli",
        Status::DnsFailed => "DNS yanıtı yok",
        _ => "IP engelli",
    }
}

/// The state of each site without a bypass and with the winning strategy.
fn by_site(sites: &[String], report: &Report) -> [Vec<(String, Status)>; 2] {
    let rank = |s: Status| if s.is_dpi() { 2 } else { (s != Status::Ok) as u8 };
    let opened = report.winner.as_ref().map_or(&[][..], |w| &w.1);
    let after: Vec<_> = report.baseline.iter().map(|(h, s)| (h.clone(), if opened.contains(h) { Status::Ok } else { *s })).collect();
    [&report.baseline, &after].map(|hosts| quietbox_common::by_site(sites, hosts, rank))
}

async fn scan(path: &str, emit: &dyn Fn(Value)) -> Res<Value> {
    let config = load(path)?;
    let sites = config.probe_domains();
    if sites.is_empty() {
        return Err("Önce en az bir site açın.".into());
    }
    emit(json!({ "type": "dns" }));
    let results = dns_resolver::benchmark(servers(&config), &sites).await;
    let dns = dns_resolver::recommend(&results)
        .ok_or("Hiçbir DNS sunucusundan düzgün yanıt alınamadı; internet bağlantınızı kontrol edin.")?
        .spec
        .clone();
    let server = Arc::new(dns.parse::<Server>().map_err(turkish::error)?);
    // tested where the proxy will connect to, reported as the site
    let [site, cdn] = ARKADIUM;
    let on_event = |e| emit(match e {
        Event::Baseline(domain, s) | Event::Probe(domain, s) => json!({ "type": "site", "domain": swap(domain, cdn, site), "state": state(s) }),
        Event::Trying { index, total, .. } => json!({ "type": "trying", "index": index, "total": total }),
    });
    let mut hosts: Vec<_> = quietbox_common::scan_hosts(&sites).into_iter().map(|h| swap(h, site, cdn)).collect();
    hosts.dedup(); // the two are neighbours
    let (candidates, mut runner) = (blockcheck::stream_candidates(), ProxyRunner::default());
    let (report, (udp_ttl, udp_blocked)) = tokio::join!(
        blockcheck::scan(&hosts, server, &candidates, &mut runner, on_event),
        blockcheck::find_udp_ttl(config.udp_ttl, quietbox_common::udp_checks(&sites).collect()),
    );
    let mut report = report.map_err(turkish::error)?;
    let tested = report.baseline.iter_mut().map(|b| &mut b.0).chain(report.winner.iter_mut().flat_map(|w| &mut w.1));
    tested.for_each(|h| *h = swap(std::mem::take(h), cdn, site));

    let _lock = CONFIG.lock().unwrap();
    // read again: the user may have changed something while this ran
    let mut config = load(path)?;
    config.dns_server = dns;
    config.udp_ttl = udp_ttl;
    let [before, after] = by_site(&sites, &report);
    let opened: Vec<&String> = before.iter().zip(&after).filter(|(b, a)| b.1.is_dpi() && a.1 == Status::Ok).map(|(b, _)| &b.0).collect();
    let mut strategy = Value::Null;
    if let Some((s, _)) = &report.winner {
        strategy = s.to_string().into();
        config.health_site = opened.first().map(|s| s.to_string()).unwrap_or_default();
        // no domains: for all sites
        let new = Profile { name: SCAN_PROFILE.into(), strategy: s.clone(), domains: vec![] };
        config.active = new.name.clone();
        match config.profiles.iter_mut().find(|p| p.name == new.name) {
            Some(old) => *old = new,
            None => config.profiles.push(new),
        }
    }
    save(&config, path)?;
    // so far the app has only seen the main host of each site, under the last strategy tried
    for (domain, s) in &after {
        emit(json!({ "type": "site", "domain": domain, "state": state(*s) }));
    }
    let blocked = before.iter().filter(|b| b.1.is_dpi()).count();
    let unfixable = after.iter().filter(|a| a.1 != Status::Ok && !a.1.is_dpi()).count();
    Ok(json!({ "blocked": blocked, "opened": opened.len(), "unfixable": unfixable, "strategy": strategy, "udp_blocked": udp_blocked }))
}

/// Finds the best DNS server and strategy and saves them. Blocks; progress goes to `callback` on
/// the calling thread.
///
/// # Safety
/// `path` is a NUL-terminated string. `callback` may be called with `ctx` until this returns.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_blockcheck(path: *const c_char, callback: Option<EventCallback>, ctx: *mut c_void) -> *mut c_char {
    reply((|| {
        let path = unsafe { text(path)? };
        let (tx, rx) = oneshot::channel();
        {
            let mut running = SCAN.lock().unwrap();
            if running.is_some() {
                return Err("Kurulum zaten çalışıyor.".into());
            }
            *running = Some(tx);
        }
        let emit = |v: Value| {
            if let (Some(f), Ok(s)) = (callback, CString::new(v.to_string())) {
                f(ctx, s.as_ptr());
            }
        };
        let result = runtime().and_then(|rt| {
            rt.block_on(async {
                tokio::select! {
                    r = scan(path, &emit) => r,
                    _ = rx => Err("Kurulum iptal edildi.".into()),
                }
            })
        });
        SCAN.lock().unwrap().take();
        result
    })())
}

#[unsafe(no_mangle)]
pub extern "C" fn qb_blockcheck_cancel() {
    // the slot stays taken until qb_blockcheck returns
    if let Some(tx) = SCAN.lock().unwrap().as_mut() {
        let (empty, _) = oneshot::channel();
        let _ = std::mem::replace(tx, empty).send(());
    }
}

fn notify(callback: Option<StatusCallback>, ctx: usize, running: bool, message: &str) {
    if let (Some(f), Ok(s)) = (callback, CString::new(message)) {
        f(ctx as *mut c_void, running as i32, s.as_ptr());
    }
}

fn start_proxy(path: &str, port: u16) -> Res<Runtime> {
    let config = load(path)?;
    let profile = match config.active_profile() {
        Some(p) if matches!(p.strategy.kind, Kind::Stream(_)) => p.clone(),
        _ => Profile { name: String::new(), strategy: DEFAULT_STRATEGY.parse()?, domains: vec![] },
    };
    let server = Arc::new(config.dns_server.parse::<Server>().map_err(turkish::error)?);
    let dns = server.clone();
    let resolve: proxy::Resolve = Arc::new(move |host| {
        let server = server.clone();
        let host = swap(host, ARKADIUM[0], ARKADIUM[1]);
        Box::pin(async move { server.lookup(&host).await })
    });
    let listener = TcpListener::bind(("127.0.0.1", port)).map_err(turkish::error)?;
    listener.set_nonblocking(true).map_err(turkish::error)?;
    let rt = runtime()?;
    let listener = {
        let _guard = rt.enter();
        tokio::net::TcpListener::from_std(listener).map_err(turkish::error)?
    };
    let inner = rt.block_on(tokio::net::TcpListener::bind(("127.0.0.1", 0))).map_err(turkish::error)?;
    let addr = inner.local_addr().map_err(turkish::error)?;
    rt.spawn(proxy::serve(inner, Arc::new(profile), resolve));
    rt.spawn(udp::serve(listener, addr, dns, config.udp_ttl));
    Ok(rt)
}

/// Makes connections opened from now on leave through this interface; NULL or 0 removes it.
///
/// # Safety
/// `name` is NULL or a NUL-terminated string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_set_interface(name: *const c_char, index: u32) {
    let name = unsafe { text(name) }.ok();
    net::set_interface(name.map(String::from).zip(NonZeroU32::new(index)));
}

/// Starts SOCKS5 and HTTP CONNECT on 127.0.0.1:`port` with the saved profile and DNS server,
/// replacing a running proxy.
///
/// # Safety
/// `path` is a NUL-terminated string. `callback` may be called with `ctx` until `qb_proxy_stop`
/// returns.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_proxy_start(path: *const c_char, port: u16, callback: Option<StatusCallback>, ctx: *mut c_void) -> *mut c_char {
    qb_proxy_stop();
    let ctx = ctx as usize;
    let started = unsafe { text(path) }.and_then(|p| start_proxy(p, port));
    status(match started {
        Ok(rt) => {
            *PROXY.lock().unwrap() = Some(Proxy { _runtime: rt, callback, ctx });
            notify(callback, ctx, true, &format!("127.0.0.1:{port}"));
            Ok(())
        }
        Err(e) => {
            notify(callback, ctx, false, &e);
            Err(e)
        }
    })
}

#[unsafe(no_mangle)]
pub extern "C" fn qb_proxy_stop() {
    let old = PROXY.lock().unwrap().take();
    if let Some(p) = old {
        let (callback, ctx) = (p.callback, p.ctx);
        drop(p); // closes the listener and every connection
        notify(callback, ctx, false, "");
    }
}

/// The interface in use, then what became of the latest UDP flows and TCP connections, one per line.
#[unsafe(no_mangle)]
pub extern "C" fn qb_proxy_log() -> *mut c_char {
    let interface = net::interface().map_or("-".into(), |i| i.0);
    give(turkish::error([vec![interface], udp::recent(), proxy::recent()].concat().join("\n")))
}

/// Packet desync for the active profile, NULL unless it has a `--dpi-desync` strategy.
///
/// # Safety
/// `path` is a NUL-terminated string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_engine_new(path: *const c_char) -> *mut Engine {
    let engine = || Engine::new(load(unsafe { text(path) }.ok()?).ok()?.active_profile()?.clone());
    engine().map_or(ptr::null_mut(), |e| Box::into_raw(Box::new(e)))
}

/// Feeds one outgoing IP packet. `emit` gets the packets to send instead. Returns 1 if the input
/// must be dropped, 0 if it must also be sent unchanged.
///
/// # Safety
/// `engine` comes from `qb_engine_new` and is used by one thread at a time; `packet` points to
/// `len` readable bytes.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_engine_process(engine: *mut Engine, packet: *const u8, len: usize, emit: PacketCallback, ctx: *mut c_void) -> i32 {
    if engine.is_null() || packet.is_null() {
        return 0;
    }
    let (engine, packet) = unsafe { (&mut *engine, std::slice::from_raw_parts(packet, len)) };
    let mut out = vec![];
    let verdict = engine.process(packet, Instant::now(), &mut out);
    for p in out {
        emit(ctx, p.data.as_ptr(), p.data.len());
    }
    (verdict == Verdict::Drop) as i32
}

/// # Safety
/// `engine` is NULL or comes from `qb_engine_new`, not freed before.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_engine_free(engine: *mut Engine) {
    if !engine.is_null() {
        drop(unsafe { Box::from_raw(engine) });
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{
        io::{Read, Write},
        net::TcpStream,
    };

    fn temp(name: &str) -> (std::path::PathBuf, CString) {
        let p = std::env::temp_dir().join(format!("quietbox-ffi-{}-{name}.toml", std::process::id()));
        let _ = std::fs::remove_file(&p);
        let c = CString::new(p.to_str().unwrap()).unwrap();
        (p, c)
    }

    fn take(p: *mut c_char) -> Option<String> {
        (!p.is_null()).then(|| {
            let s = unsafe { CStr::from_ptr(p) }.to_str().unwrap().to_string();
            unsafe { qb_string_free(p) };
            s
        })
    }

    fn loaded(path: &CString) -> Value {
        serde_json::from_str::<Value>(&take(unsafe { qb_config_load(path.as_ptr()) }).unwrap()).unwrap()["ok"].clone()
    }

    fn put(path: &CString, config: &Value) -> Option<String> {
        let json = CString::new(config.to_string()).unwrap();
        take(unsafe { qb_config_save(path.as_ptr(), json.as_ptr()) })
    }

    #[test]
    fn config_round_trip_and_toggles() {
        let (file, path) = temp("config");
        let mut c = loaded(&path);
        c["profiles"] = json!([{ "name": "a", "strategy": "--tlsrec=midsld", "domains": [] }]);
        assert_eq!(put(&path, &c), None);
        assert_eq!(take(unsafe { qb_toggle(path.as_ptr(), 0, ptr::null()) }), None);
        assert_eq!(take(unsafe { qb_toggle(path.as_ptr(), 0, c"saily.com".as_ptr()) }), None);
        let after = loaded(&path);
        assert_eq!(after["categories"][0]["enabled"], false);
        assert_eq!(after["categories"][2]["probes"][2]["enabled"], false);
        assert_eq!(after["profiles"], c["profiles"]);

        c["profiles"][0]["strategy"] = "--nope".into();
        assert_eq!(put(&path, &c).unwrap(), "desteklenmeyen seçenek '--nope'");
        c["profiles"][0]["strategy"] = "--dpi-desync=multisplit".into();
        assert!(put(&path, &c).unwrap().starts_with("iOS'ta"));
        assert_eq!(loaded(&path), after);
        std::fs::remove_file(file).unwrap();
    }

    #[test]
    fn sites_are_added_and_removed() {
        let (file, path) = temp("sites");
        let add = |s: &CStr| take(unsafe { qb_add_site(path.as_ptr(), s.as_ptr()) });
        let custom = || loaded(&path)["categories"].as_array().unwrap().iter().find(|c| c["name"] == quietbox_common::CUSTOM).unwrap()["probes"].clone();
        assert_eq!(add(c"https://Example.com/x"), None);
        assert_eq!(custom(), json!([{ "domain": "example.com", "enabled": true }]));
        assert_eq!(add(c"example.com").unwrap(), "example.com zaten listede.");
        assert_eq!(add(c"nope").unwrap(), "'nope' geçerli bir alan adı değil.");
        assert_eq!(take(unsafe { qb_remove_site(path.as_ptr(), c"example.com".as_ptr()) }), None);
        assert_eq!(custom(), json!([]));
        std::fs::remove_file(file).unwrap();
    }

    #[test]
    fn only_the_bare_domain_is_swapped() {
        let dialed = ["Arkadium.com", "www.arkadium.com", "notarkadium.com"].map(|h| swap(h.into(), ARKADIUM[0], ARKADIUM[1]));
        assert_eq!(dialed, ["www.arkadium.com", "www.arkadium.com", "notarkadium.com"]);
    }

    #[test]
    fn a_site_is_open_only_with_all_its_hosts() {
        let sites = ["discord.com", "roblox.com"].map(String::from);
        let baseline = [("discord.com", Status::Reset), ("cdn.discordapp.com", Status::Timeout), ("roblox.com", Status::Reset), ("c0.rbxcdn.com", Status::Reset)];
        let opened = ["discord.com", "cdn.discordapp.com", "roblox.com"].map(String::from).to_vec();
        let report = Report { baseline: baseline.map(|(h, s)| (h.to_string(), s)).to_vec(), winner: Some((DEFAULT_STRATEGY.parse().unwrap(), opened)) };
        let [before, after] = by_site(&sites, &report);
        assert!(before.iter().all(|b| b.1.is_dpi()));
        assert_eq!(after.iter().map(|a| a.1).collect::<Vec<_>>(), [Status::Ok, Status::Reset]);
    }

    /// Fails once the addresses in quietbox-common are out of date.
    #[tokio::test]
    #[ignore = "needs the internet"]
    async fn real_udp_servers_answer() {
        let checks = quietbox_common::udp_checks(&["discord.com", "roblox.com"].map(String::from)).collect();
        assert_eq!(blockcheck::find_udp_ttl(5, checks).await, (5, vec![]));
    }

    #[test]
    fn scan_needs_a_site() {
        let (file, path) = temp("scan");
        let mut c = loaded(&path);
        for category in c["categories"].as_array_mut().unwrap() {
            category["enabled"] = false.into();
        }
        assert_eq!(put(&path, &c), None);
        for _ in 0..2 {
            let r = take(unsafe { qb_blockcheck(path.as_ptr(), None, ptr::null_mut()) }).unwrap();
            assert!(r.contains("en az bir site"), "{r}");
        }
        std::fs::remove_file(file).unwrap();
    }

    extern "C" fn record(ctx: *mut c_void, running: i32, _: *const c_char) {
        unsafe { &mut *ctx.cast::<Vec<i32>>() }.push(running);
    }

    #[test]
    fn proxy_starts_relays_and_stops() {
        let (_, path) = temp("proxy");
        let server = TcpListener::bind("127.0.0.1:0").unwrap();
        let target = server.local_addr().unwrap().port();
        let port = TcpListener::bind("127.0.0.1:0").unwrap().local_addr().unwrap().port();
        let mut seen: Vec<i32> = vec![];
        let ctx = (&raw mut seen).cast();
        assert_eq!(take(unsafe { qb_proxy_start(path.as_ptr(), port, Some(record), ctx) }), None);

        let mut socks = TcpStream::connect(("127.0.0.1", port)).unwrap();
        socks.write_all(&[&[5, 1, 0, 5, 1, 0, 1, 127, 0, 0, 1][..], &target.to_be_bytes()].concat()).unwrap();
        let mut reply = [0; 12];
        socks.read_exact(&mut reply).unwrap();
        assert_eq!(reply[..4], [5, 0, 5, 0]);
        socks.write_all(b"hello").unwrap();
        let mut got = [0; 5];
        server.accept().unwrap().0.read_exact(&mut got).unwrap();
        assert_eq!(&got, b"hello");

        let mut http = TcpStream::connect(("127.0.0.1", port)).unwrap();
        http.write_all(format!("CONNECT 127.0.0.1:{target} HTTP/1.1\r\n\r\n").as_bytes()).unwrap();
        let mut head = [0; 12];
        http.read_exact(&mut head).unwrap();
        assert_eq!(&head, b"HTTP/1.1 200");

        qb_proxy_stop();
        assert_eq!(seen, [1, 0]);
        assert!(TcpStream::connect(("127.0.0.1", port)).is_err());
    }

    extern "C" fn collect(ctx: *mut c_void, data: *const u8, len: usize) {
        unsafe { &mut *ctx.cast::<Vec<Vec<u8>>>() }.push(unsafe { std::slice::from_raw_parts(data, len) }.to_vec());
    }

    #[test]
    fn packets_are_desynced() {
        let (file, path) = temp("engine");
        let strategy = "--dpi-desync=multisplit --dpi-desync-split-pos=2".parse().unwrap();
        let profile = Profile { name: "p".into(), strategy, domains: vec![] };
        Config { active: "p".into(), profiles: vec![profile], ..Default::default() }.save(&file).unwrap();
        let engine = unsafe { qb_engine_new(path.as_ptr()) };
        assert!(!engine.is_null());

        let data = b"GET / HTTP/1.1\r\nHost: discord.com\r\n\r\n";
        let total = (40 + data.len()) as u16;
        let mut packet = vec![0x45, 0];
        packet.extend(total.to_be_bytes());
        packet.extend([0, 1, 0x40, 0, 64, 6, 0, 0, 10, 0, 0, 1, 1, 2, 3, 4]); // IPv4
        packet.extend([0xC0, 0, 0, 80, 0, 0, 0, 1, 0, 0, 0, 1, 0x50, 0x18, 1, 0, 0, 0, 0, 0]); // TCP
        packet.extend(data);
        let mut out: Vec<Vec<u8>> = vec![];
        let ctx = (&raw mut out).cast();
        assert_eq!(unsafe { qb_engine_process(engine, packet.as_ptr(), packet.len(), collect, ctx) }, 1);
        assert_eq!(out.iter().map(|p| p.len() - 40).collect::<Vec<_>>(), [2, data.len() - 2]);
        unsafe { qb_engine_free(engine) };
        std::fs::remove_file(file).unwrap();
    }
}

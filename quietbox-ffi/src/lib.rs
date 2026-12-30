//! C interface to quietbox-core. `include/quietbox_ffi.h` says what each function does.
//! Strings are NUL-terminated and stay valid for the call; a callback may be called until its function (for the proxy,
//! `qb_proxy_stop`) returns.
#![allow(clippy::missing_safety_doc)]
mod i18n;
mod udp;

use blockcheck::{Event, ProxyRunner, Status};
use core_engine::{
    config::{Config, Profile, clean_domain},
    net,
    proxy,
    sites,
    strategy::Kind,
};
use dns_resolver::{BenchResult, Protocol, Server};
use i18n::tr;
use serde_json::{Value, json};
use std::{
    ffi::{CStr, CString, c_char, c_void},
    net::TcpListener,
    num::NonZeroU32,
    path::Path,
    ptr,
    sync::{Arc, Mutex},
};
use tokio::{runtime::Runtime, sync::oneshot};

/// The profile the setup makes; the app translates the name.
const SCAN_PROFILE: &str = "Automatic";
const DEFAULT_STRATEGY: &str = "--split-pos=2";
/// The server of the first never answers a ClientHello in two TLS records, which may be all that gets past the DPI.
/// The CDN behind the second takes it, and has a certificate for both.
const ARKADIUM: [&str; 2] = ["arkadium.com", "www.arkadium.com"];

pub type StatusCallback = extern "C" fn(ctx: *mut c_void, running: i32, message: *const c_char);
pub type EventCallback = extern "C" fn(ctx: *mut c_void, json: *const c_char);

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
    Config::load(Path::new(path)).map_err(|e| tr!("Ayarlar okunamadı: {}", "Could not read the settings: {}", "Не удалось прочитать настройки: {}", i18n::error(e)))
}

fn save(config: &Config, path: &str) -> Res<()> {
    config.save(Path::new(path)).map_err(|e| tr!("Ayarlar kaydedilemedi: {}", "Could not save the settings: {}", "Не удалось сохранить настройки: {}", i18n::error(e)))
}

fn runtime() -> Res<Runtime> {
    tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build().map_err(i18n::error)
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_string_free(s: *mut c_char) {
    if !s.is_null() {
        drop(unsafe { CString::from_raw(s) });
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_set_language(code: *const c_char) {
    i18n::set(unsafe { text(code) }.unwrap_or_default());
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_config_load(path: *const c_char) -> *mut c_char {
    reply(unsafe { text(path) }.and_then(load).and_then(|c| serde_json::to_value(c).map_err(|e| e.to_string())))
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_config_save(path: *const c_char, config: *const c_char) -> *mut c_char {
    status((|| {
        let (path, json) = unsafe { (text(path)?, text(config)?) };
        let config: Config = serde_json::from_str(json).map_err(|e| {
            let e = e.to_string();
            i18n::error(e.split(" at line ").next().unwrap_or(&e))
        })?;
        if config.profiles.iter().any(|p| matches!(p.strategy.kind, Kind::Packet(_))) {
            return Err(tr!("iOS'ta --split-pos ve --tlsrec seçeneklerini kullanın.", "On iOS, use the --split-pos and --tlsrec options.", "На iOS используйте параметры --split-pos и --tlsrec."));
        }
        for spec in config.dns_custom.iter().chain([&config.dns_server]) {
            spec.parse::<Server>().map_err(i18n::error)?;
        }
        let _lock = CONFIG.lock().unwrap();
        save(&config, path)
    })())
}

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

#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_add_site(path: *const c_char, site: *const c_char) -> *mut c_char {
    status((|| {
        let (path, site) = unsafe { (text(path)?, text(site)?) };
        let domain = clean_domain(site).ok_or_else(|| tr!("'{site}' geçerli bir alan adı değil.", "'{site}' is not a valid domain.", "'{site}' — недопустимый домен."))?;
        let _lock = CONFIG.lock().unwrap();
        let mut config = load(path)?;
        if !config.add_probe(domain.clone()) {
            return Err(tr!("{domain} zaten listede.", "{domain} is already in the list.", "{domain} уже есть в списке."));
        }
        save(&config, path)
    })())
}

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

/// Codes, which the app translates.
fn state(s: Status) -> &'static str {
    match s {
        Status::Ok => "ok",
        _ if s.is_dpi() => "blocked",
        Status::DnsFailed => "dns",
        _ => "ip",
    }
}

async fn scan(path: &str, emit: &dyn Fn(Value)) -> Res<Value> {
    let config = load(path)?;
    let wanted = config.probe_domains();
    if wanted.is_empty() {
        return Err(tr!("Önce en az bir site açın.", "Turn on at least one site first.", "Сначала включите хотя бы один сайт."));
    }
    emit(json!({ "type": "dns" }));
    let results = dns_resolver::benchmark(servers(&config), &wanted).await;
    let dns = dns_resolver::recommend(&results)
        .ok_or_else(|| tr!(
            "Hiçbir DNS sunucusundan düzgün yanıt alınamadı; internet bağlantınızı kontrol edin.",
            "No DNS server gave a usable answer; check your internet connection.",
            "Ни один DNS-сервер не дал верного ответа; проверьте подключение к интернету.",
        ))?
        .spec
        .clone();
    let server = Arc::new(dns.parse::<Server>().map_err(i18n::error)?);
    // tested where the proxy will connect to, reported as the site
    let [site, cdn] = ARKADIUM;
    let on_event = |e| emit(match e {
        Event::Baseline(domain, s) | Event::Probe(domain, s) => json!({ "type": "site", "domain": swap(domain, cdn, site), "state": state(s) }),
        Event::Trying { index, total, .. } => json!({ "type": "trying", "index": index, "total": total }),
    });
    let mut hosts: Vec<_> = sites::scan_hosts(&wanted).into_iter().map(|h| swap(h, site, cdn)).collect();
    hosts.dedup(); // the two are neighbours
    let (candidates, mut runner) = (blockcheck::stream_candidates(), ProxyRunner::default());
    let (report, (udp_ttl, udp_blocked)) = tokio::join!(
        blockcheck::scan(&hosts, server, &candidates, &mut runner, on_event),
        blockcheck::find_udp_ttl(config.udp_ttl, sites::udp_checks(&wanted)),
    );
    let mut report = report.map_err(i18n::error)?;
    let tested = report.baseline.iter_mut().map(|b| &mut b.0).chain(report.winner.iter_mut().flat_map(|w| &mut w.1));
    tested.for_each(|h| *h = swap(std::mem::take(h), cdn, site));

    let _lock = CONFIG.lock().unwrap();
    // read again: the user may have changed something while this ran
    let mut config = load(path)?;
    config.dns_server = dns;
    config.udp_ttl = udp_ttl;
    let summary = report.summary(&wanted);
    config.disable_probes(&summary.ip_blocked);
    let mut strategy = Value::Null;
    if let Some((s, _)) = &report.winner {
        strategy = s.to_string().into();
        // no domains: for all sites
        config.activate(Profile { name: SCAN_PROFILE.into(), strategy: s.clone(), domains: vec![] });
    }
    save(&config, path)?;
    // so far the app has only seen the main host of each site, under the last strategy tried
    for (domain, s) in &summary.sites {
        emit(json!({ "type": "site", "domain": domain, "state": state(*s) }));
    }
    Ok(json!({ "blocked": summary.blocked, "opened": summary.opened.len(), "unfixable": summary.unfixable, "ip_blocked": summary.ip_blocked, "strategy": strategy, "udp_blocked": udp_blocked }))
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_blockcheck(path: *const c_char, callback: Option<EventCallback>, ctx: *mut c_void) -> *mut c_char {
    reply((|| {
        let path = unsafe { text(path)? };
        let (tx, rx) = oneshot::channel();
        {
            let mut running = SCAN.lock().unwrap();
            if running.is_some() {
                return Err(tr!("Kurulum zaten çalışıyor.", "Setup is already running.", "Настройка уже выполняется."));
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
                    _ = rx => Err(tr!("Kurulum iptal edildi.", "Setup was cancelled.", "Настройка отменена.")),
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
    let server = Arc::new(config.dns_server.parse::<Server>().map_err(i18n::error)?);
    let dns = server.clone();
    let resolve: proxy::Resolve = Arc::new(move |host| {
        let server = server.clone();
        let host = swap(host, ARKADIUM[0], ARKADIUM[1]);
        Box::pin(async move { server.lookup(&host).await })
    });
    let listener = TcpListener::bind(("127.0.0.1", port)).map_err(i18n::error)?;
    listener.set_nonblocking(true).map_err(i18n::error)?;
    let rt = runtime()?;
    let listener = {
        let _guard = rt.enter();
        tokio::net::TcpListener::from_std(listener).map_err(i18n::error)?
    };
    let inner = rt.block_on(tokio::net::TcpListener::bind(("127.0.0.1", 0))).map_err(i18n::error)?;
    let addr = inner.local_addr().map_err(i18n::error)?;
    rt.spawn(proxy::serve(inner, Arc::new(profile), resolve, true));
    rt.spawn(udp::serve(listener, addr, dns, config.udp_ttl));
    Ok(rt)
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn qb_set_interface(name: *const c_char, index: u32) {
    let name = unsafe { text(name) }.ok();
    net::set_interface(name.map(String::from).zip(NonZeroU32::new(index)));
}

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

#[unsafe(no_mangle)]
pub extern "C" fn qb_proxy_log() -> *mut c_char {
    let interface = net::interface().map_or("-".into(), |i| i.0);
    give(i18n::error([vec![interface], udp::recent(), proxy::recent()].concat().join("\n")))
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
        assert_eq!(take(unsafe { qb_toggle(path.as_ptr(), 0, c"discord.com".as_ptr()) }), None);
        let after = loaded(&path);
        assert_eq!(after["categories"][0]["enabled"], false);
        assert_eq!(after["categories"][0]["probes"][0]["enabled"], false);
        assert_eq!(after["profiles"], c["profiles"]);

        c["profiles"][0]["strategy"] = "--nope".into();
        assert_eq!(put(&path, &c).unwrap(), "desteklenmeyen seçenek '--nope'");
        c["profiles"][0]["strategy"] = "--dpi-desync=multisplit".into();
        assert!(put(&path, &c).unwrap().starts_with("iOS'ta"));
        assert_eq!(loaded(&path), after);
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
}

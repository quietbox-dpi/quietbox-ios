//! C interface to quietbox-core, declared for Swift in `quietbox.h`.
use core_engine::{config::Profile, proxy};
use std::{net::TcpListener, sync::{Arc, Mutex}};
use tokio::runtime::Runtime;

static RUNNING: Mutex<Option<(Runtime, u16)>> = Mutex::new(None);

fn start() -> Option<(Runtime, u16)> {
    let listener = TcpListener::bind("127.0.0.1:0").ok()?;
    listener.set_nonblocking(true).ok()?;
    let port = listener.local_addr().ok()?.port();
    // shortcut: one fixed strategy and the system resolver, until setup (blockcheck, dns-resolver) is ported
    let profile = Arc::new(Profile { name: "default".into(), strategy: "--split-pos=2".parse().ok()?, domains: vec![] });
    let resolve: proxy::Resolve = Arc::new(|host| {
        Box::pin(async move { Ok(tokio::net::lookup_host((host, 0)).await?.map(|a| a.ip()).collect()) })
    });
    let rt = tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build().ok()?;
    rt.spawn(async move {
        let listener = tokio::net::TcpListener::from_std(listener)?;
        proxy::serve(listener, profile, resolve).await
    });
    Some((rt, port))
}

/// Starts the local proxy, or keeps the running one. Returns its port, 0 on failure.
#[unsafe(no_mangle)]
pub extern "C" fn qb_start() -> u16 {
    let mut running = RUNNING.lock().unwrap();
    if running.is_none() {
        *running = start();
    }
    running.as_ref().map_or(0, |(_, port)| *port)
}

#[unsafe(no_mangle)]
pub extern "C" fn qb_stop() {
    RUNNING.lock().unwrap().take();
}

#[cfg(test)]
mod tests {
    use std::{io::{Read, Write}, net::TcpStream};

    #[test]
    fn starts_answers_and_stops() {
        let port = super::qb_start();
        assert_ne!(port, 0);
        assert_eq!(super::qb_start(), port);
        let mut c = TcpStream::connect(("127.0.0.1", port)).unwrap();
        c.write_all(&[5, 1, 0]).unwrap();
        let mut reply = [0; 2];
        c.read_exact(&mut reply).unwrap();
        assert_eq!(reply, [5, 0]);
        super::qb_stop();
        assert!(TcpStream::connect(("127.0.0.1", port)).is_err());
    }
}

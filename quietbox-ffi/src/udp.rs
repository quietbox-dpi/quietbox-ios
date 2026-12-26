//! SOCKS5 UDP ASSOCIATE (RFC 1928), which core's proxy does not have. Sits in front of it and hands
//! every other request over.
use core_engine::net;
use dns_resolver::Server;
use std::{
    collections::{HashMap, HashSet},
    io,
    net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr},
    sync::Arc,
    time::Duration,
};
use tokio::{
    io::{AsyncReadExt, AsyncWriteExt, copy_bidirectional},
    net::{TcpListener, TcpStream, UdpSocket},
    task::JoinSet,
    time::{sleep, timeout},
};

const HANDSHAKE_TIMEOUT: Duration = Duration::from_secs(10);
const MAX_DNS_IN_FLIGHT: usize = 64;
// shortcut: fixed, as the setup only measures TCP; make them part of the strategy if some provider needs others
const FAKE_TTL: u32 = 5;
const FAKE_REPEATS: usize = 6;

/// Serves until dropped, which also closes open connections. `proxy` is where core's proxy listens.
pub async fn serve(listener: TcpListener, proxy: SocketAddr, dns: Arc<Server>) {
    let mut tasks = JoinSet::new();
    loop {
        tokio::select! {
            conn = listener.accept() => match conn {
                Ok((c, _)) => {
                    let dns = dns.clone();
                    // a failed connection only concerns its client
                    tasks.spawn(async move { let _ = handle(c, proxy, dns).await; });
                }
                // e.g. out of file descriptors: wait for connections to finish
                Err(_) => sleep(Duration::from_millis(100)).await,
            },
            Some(_) = tasks.join_next() => {}
        }
    }
}

async fn handle(mut client: TcpStream, proxy: SocketAddr, dns: Arc<Server>) -> io::Result<()> {
    client.set_nodelay(true)?;
    let mut version = [0];
    timeout(HANDSHAKE_TIMEOUT, client.peek(&mut version)).await??;
    let mut head = [0; 4];
    if version[0] == 5 {
        let accepted = timeout(HANDSHAKE_TIMEOUT, async {
            let mut methods = vec![0; client.read_u16().await? as usize & 0xFF];
            client.read_exact(&mut methods).await?;
            let accepted = methods.contains(&0);
            client.write_all(&[5, if accepted { 0 } else { 0xFF }]).await?;
            if accepted {
                client.read_exact(&mut head).await?;
            }
            io::Result::Ok(accepted)
        })
        .await??;
        if !accepted {
            return Ok(());
        }
        if head[..2] == [5, 3] {
            return associate(client, dns).await;
        }
    }
    let mut proxy = TcpStream::connect(proxy).await?;
    proxy.set_nodelay(true)?;
    if version[0] == 5 {
        // the greeting is already answered, so repeat it for the proxy
        proxy.write_all(&[5, 1, 0]).await?;
        proxy.read_exact(&mut [0; 2]).await?;
        proxy.write_all(&head).await?;
    }
    copy_bidirectional(&mut client, &mut proxy).await.map(|_| ())
}

async fn open(ip: IpAddr) -> io::Result<UdpSocket> {
    let s = UdpSocket::bind((ip, 0)).await?;
    net::bind(&s, SocketAddr::new(ip, 0))?;
    Ok(s)
}

/// Whether `ip` is on the internet. Anything nearer would receive the fakes.
fn is_remote(ip: Ipv4Addr) -> bool {
    let shared = ip.octets()[0] == 100 && ip.octets()[1] & 0xC0 == 64; // carrier NAT
    !(ip.is_private() || ip.is_loopback() || ip.is_link_local() || ip.is_multicast() || ip.is_broadcast() || ip.is_unspecified() || shared)
}

/// Junk that expires on the way, so that DPI judges the flow by it and the server never sees it.
/// The content is core's (and zapret's) fake for unknown UDP protocols.
async fn send_fakes(s: &UdpSocket, to: SocketAddr) -> io::Result<()> {
    let normal = s.ttl()?;
    s.set_ttl(FAKE_TTL)?;
    for _ in 0..FAKE_REPEATS {
        let _ = s.send_to(&[0; 64], to).await;
    }
    s.set_ttl(normal)
}

/// Relays datagrams for as long as the client keeps `control` open.
async fn associate(mut control: TcpStream, dns: Arc<Server>) -> io::Result<()> {
    let relay = Arc::new(UdpSocket::bind((Ipv4Addr::LOCALHOST, 0)).await?);
    let v4 = open(Ipv4Addr::UNSPECIFIED.into()).await?;
    let v6 = open(Ipv6Addr::UNSPECIFIED.into()).await.ok();
    let port = relay.local_addr()?.port().to_be_bytes();
    control.write_all(&[5, 0, 0, 1, 127, 0, 0, 1, port[0], port[1]]).await?;

    let mut client = None;
    let mut names: HashMap<String, IpAddr> = HashMap::new();
    let mut faked = HashSet::new();
    let mut queries = JoinSet::new();
    let mut rest = [0; 256]; // the end of the request, not needed
    let mut buf = vec![0; 0xFFFF];
    loop {
        let from = tokio::select! {
            r = control.read(&mut rest) => match r? {
                0 => return Ok(()),
                _ => continue,
            },
            Some(_) = queries.join_next() => continue,
            r = relay.readable() => { r?; &*relay }
            r = v4.readable() => { r?; &v4 }
            r = async { v6.as_ref().unwrap().readable().await }, if v6.is_some() => { r?; v6.as_ref().unwrap() }
        };
        let (n, peer) = match from.try_recv_from(&mut buf) {
            Ok(r) => r,
            Err(e) if e.kind() == io::ErrorKind::WouldBlock => continue,
            // iOS kills sockets of a suspended app: let the client open a new association
            Err(e) => return Err(e),
        };
        // a datagram that cannot be delivered is lost, as anywhere on UDP
        if !std::ptr::eq(from, &*relay) {
            if let Some(client) = client {
                let _ = relay.send_to(&[&header(peer), &buf[..n]].concat(), client).await;
            }
            continue;
        }
        if *client.get_or_insert(peer) != peer {
            continue; // another app
        }
        let Some((host, port, start)) = parse(&buf[..n]) else { continue };
        let (head, data) = buf[..n].split_at(start);
        match port {
            // plain DNS is poisoned: answer from the selected server
            53 => {
                if queries.len() < MAX_DNS_IN_FLIGHT {
                    let (mut answer, query) = (head.to_vec(), data.to_vec());
                    let (dns, relay) = (dns.clone(), relay.clone());
                    queries.spawn(async move {
                        if let Ok(a) = dns.exchange(&query).await {
                            answer.extend(a);
                            let _ = relay.send_to(&answer, peer).await;
                        }
                    });
                }
                continue;
            }
            // shortcut: no QUIC, as the setup finds a strategy only for TCP, which apps fall back to. Relay it once QUIC is measured too
            443 => continue,
            _ => {}
        }
        let ip = match host {
            Host::Ip(ip) => ip,
            Host::Name(name) => match names.get(&name) {
                Some(ip) => *ip,
                None => {
                    // IPv4 comes first
                    let Some(ip) = dns.lookup(&name).await.ok().and_then(|ips| ips.first().copied()) else { continue };
                    names.insert(name, ip);
                    ip
                }
            },
        };
        // shortcut: IPv4 only, tokio cannot set the IPv6 hop limit; use socket2 once games need it
        if let IpAddr::V4(v4_ip) = ip
            && is_remote(v4_ip)
            && faked.insert((ip, port))
        {
            // a failure to restore the TTL would lose everything that follows
            send_fakes(&v4, (ip, port).into()).await?;
        }
        if let Some(out) = if ip.is_ipv4() { Some(&v4) } else { v6.as_ref() } {
            let _ = out.send_to(data, (ip, port)).await;
        }
    }
}

#[derive(Debug, PartialEq)]
enum Host {
    Ip(IpAddr),
    Name(String),
}

/// Destination of a datagram from the client and where its data starts. `None` for garbage and
/// fragments.
fn parse(d: &[u8]) -> Option<(Host, u16, usize)> {
    if d.get(2)? != &0 {
        return None;
    }
    let (host, end) = match d.get(3)? {
        1 => (Host::Ip(<[u8; 4]>::try_from(d.get(4..8)?).ok()?.into()), 8),
        4 => (Host::Ip(<[u8; 16]>::try_from(d.get(4..20)?).ok()?.into()), 20),
        3 => {
            let end = 5 + *d.get(4)? as usize;
            (Host::Name(String::from_utf8(d.get(5..end)?.to_vec()).ok()?), end)
        }
        _ => return None,
    };
    let port = u16::from_be_bytes(d.get(end..end + 2)?.try_into().ok()?);
    Some((host, port, end + 2))
}

fn header(from: SocketAddr) -> Vec<u8> {
    let mut h = vec![0, 0, 0];
    match from.ip() {
        IpAddr::V4(ip) => {
            h.push(1);
            h.extend(ip.octets());
        }
        IpAddr::V6(ip) => {
            h.push(4);
            h.extend(ip.octets());
        }
    }
    h.extend(from.port().to_be_bytes());
    h
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn datagram_headers() {
        for addr in ["192.0.2.1:50000", "[2001:db8::1]:50000"] {
            let addr: SocketAddr = addr.parse().unwrap();
            let h = header(addr);
            assert_eq!(parse(&h), Some((Host::Ip(addr.ip()), 50000, h.len())));
            assert!((0..h.len()).all(|n| parse(&h[..n]).is_none()));
        }
        assert_eq!(parse(b"\0\0\0\x03\x04a.tr\0\x35x"), Some((Host::Name("a.tr".into()), 53, 11)));
        assert_eq!(parse(b"\0\0\x01\x01\x01\x02\x03\x04\0\x35"), None); // fragment
        assert_eq!(parse(b"\0\0\0\x03\xffa"), None);
    }

    #[tokio::test]
    async fn fakes_come_first_and_leave_the_ttl_alone() {
        let server = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let s = open(Ipv4Addr::UNSPECIFIED.into()).await.unwrap();
        let (to, ttl) = (server.local_addr().unwrap(), s.ttl().unwrap());
        send_fakes(&s, to).await.unwrap();
        assert_eq!(s.ttl().unwrap(), ttl);
        s.send_to(b"real", to).await.unwrap();
        let mut buf = [0; 100];
        for _ in 0..FAKE_REPEATS {
            assert_eq!(server.recv(&mut buf).await.unwrap(), 64);
        }
        assert_eq!(server.recv(&mut buf).await.unwrap(), 4);

        assert!(["128.116.1.1", "100.128.0.1"].iter().all(|ip| is_remote(ip.parse().unwrap())));
        assert!(!["192.168.1.1", "100.64.0.1", "127.0.0.1", "224.0.0.251"].iter().any(|ip| is_remote(ip.parse().unwrap())));
    }

    #[tokio::test]
    async fn relays_datagrams_and_answers_dns() {
        let server = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let resolver = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let dns = Arc::new(resolver.local_addr().unwrap().to_string().parse::<Server>().unwrap());
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        tokio::spawn(serve(listener, addr, dns));

        let mut control = TcpStream::connect(addr).await.unwrap();
        control.write_all(&[5, 1, 0, 5, 3, 0, 1, 0, 0, 0, 0, 0, 0]).await.unwrap();
        let mut reply = [0; 12];
        control.read_exact(&mut reply).await.unwrap();
        assert_eq!(reply[..10], [5, 0, 5, 0, 0, 1, 127, 0, 0, 1]);
        let relay = SocketAddr::from(([127, 0, 0, 1], u16::from_be_bytes([reply[10], reply[11]])));

        let c = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let mut buf = [0; 100];
        let wait = Duration::from_secs(5);
        let to_server = header(server.local_addr().unwrap());
        c.send_to(&[&to_server[..], b"ping"].concat(), relay).await.unwrap();
        let (n, from) = timeout(wait, server.recv_from(&mut buf)).await.unwrap().unwrap();
        assert_eq!(&buf[..n], b"ping");
        server.send_to(b"pong", from).await.unwrap();
        let n = timeout(wait, c.recv(&mut buf)).await.unwrap().unwrap();
        assert_eq!(buf[..n], [&to_server[..], b"pong"].concat());

        // to any address: the selected server answers
        let query = [&header("192.0.2.1:53".parse().unwrap())[..], b"id0123456789"].concat();
        c.send_to(&query, relay).await.unwrap();
        let (n, from) = timeout(wait, resolver.recv_from(&mut buf)).await.unwrap().unwrap();
        assert_eq!(&buf[..n], b"id0123456789");
        resolver.send_to(b"id\0\0answered", from).await.unwrap();
        let n = timeout(wait, c.recv(&mut buf)).await.unwrap().unwrap();
        assert_eq!(buf[..n], [&query[..10], b"id\0\0answered"].concat());

        drop(control);
        timeout(wait, async {
            // the port is free again once the association has ended
            while UdpSocket::bind(relay).await.is_err() {
                sleep(Duration::from_millis(10)).await;
            }
        })
        .await
        .unwrap();
    }
}

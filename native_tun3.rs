use super::{masque::masque_startup_timeout, masque_tunnel_mtu};
use crate::{account, masque_h2, consts, error::{AetherError, Result}, noize, quic};
use std::{fs::{File, OpenOptions}, io::{self, Read, Write}, net::{IpAddr, SocketAddr}, os::unix::{fs::OpenOptionsExt, io::AsRawFd}, process::Command};
use tokio::io::unix::AsyncFd;

fn command(args: &[&str]) -> Result<()> {
    let status = Command::new("ip").args(args).status()?;
    if !status.success() { return Err(AetherError::Masque(format!("ip {:?}: {status}", args))); }
    Ok(())
}
fn address(ip: std::net::Ipv4Addr) -> Result<()> {
    if ip.is_unspecified() { return Err(AetherError::Masque("missing IPv4 identity".into())); }
    command(&["-4", "addr", "flush", "dev", "tun0"])?;
    command(&["-4", "addr", "add", &format!("{ip}/32"), "dev", "tun0"])
}
fn open_tun(mtu: usize) -> Result<AsyncFd<File>> {
    let file = OpenOptions::new().read(true).write(true).custom_flags(libc::O_NONBLOCK | libc::O_CLOEXEC).open("/dev/net/tun")?;
    // Linux ifreq: name followed by flags; buffer large enough for both 32/64-bit ABI.
    #[repr(C, align(8))] struct Ifreq([u8; 40]);
    let mut req = Ifreq([0; 40]);
    req.0[..4].copy_from_slice(b"tun0");
    req.0[16..18].copy_from_slice(&(0x1001i16).to_ne_bytes()); // IFF_TUN | IFF_NO_PI
    if unsafe { libc::ioctl(file.as_raw_fd(), 0x400454ca as libc::c_ulong, &mut req) } < 0 { return Err(io::Error::last_os_error().into()); }
    command(&["link", "set", "dev", "tun0", "mtu", &mtu.to_string(), "up"])?;
    Ok(AsyncFd::new(file)?)
}
async fn read_packet(fd: &AsyncFd<File>, buf: &mut [u8]) -> io::Result<usize> {
    loop { let mut g = fd.readable().await?; match g.try_io(|f| { let mut file = f.get_ref(); file.read(buf) }) { Ok(r) => return r, Err(_) => continue } }
}
async fn write_packet(fd: &AsyncFd<File>, buf: &[u8]) -> io::Result<()> {
    loop { let mut g = fd.writable().await?; match g.try_io(|f| { let mut file = f.get_ref(); file.write(buf) }) { Ok(Ok(n)) if n == buf.len() => return Ok(()), Ok(Ok(_)) => return Err(io::Error::new(io::ErrorKind::WriteZero,"short TUN write")), Ok(Err(e)) => return Err(e), Err(_) => continue } }
}
pub(super) async fn run(identity: &account::Identity, peer: SocketAddr, ech: Option<Vec<u8>>, noize: noize::NoizeConfig) -> Result<()> {
    let mtu = masque_tunnel_mtu();
    let mut ipv4 = super::parse_local_v4(&identity.ipv4);
    let (chans, internals) = quic::channels();
    let quic::Channels { outbound_tx, mut inbound_rx, ctrl_tx: _ctrl } = chans;
    let (addr_tx, mut addr_rx) = tokio::sync::mpsc::channel(8);
    let (ready_tx, ready_rx) = tokio::sync::oneshot::channel();
    let mut task = if masque_h2::enabled() {
        let peer = masque_h2::h2_peer(peer);
        let cfg = masque_h2::H2TunnelConfig {
            peer, sni: crate::sni::current()?, authority: quic::default_authority().to_string(),
            path: quic::default_path().to_string(), cert_pem: identity.cert_pem.clone(),
            key_pem: identity.key_pem.clone(), local_ipv4: ipv4, quiet: false,
            pin_endpoint: true, expected_pins: consts::MASQUE_PINS, ech_config_list: ech,
        };
        log::info!("[native-tun] HTTP/2 TCP to {peer}");
        tokio::spawn(masque_h2::run(cfg, internals, Some(addr_tx), Some(ready_tx)))
    } else {
        log::info!("[native-tun] HTTP/3 QUIC to {peer}");
    let cfg = quic::TunnelConfig { peer, sni: crate::sni::current()?, authority: quic::default_authority().to_string(), path: quic::default_path().to_string(), cert_pem: identity.cert_pem.clone(), key_pem: identity.key_pem.clone(), ech_config_list: ech, noize, local_ipv4: ipv4, quiet: false, max_datagram: quic::MAX_DATAGRAM_SIZE, opener: crate::opener::current()? };
    tokio::spawn(quic::run(cfg, internals, Some(addr_tx), Some(ready_tx)))
    };
    let mut guard = crate::relay::TaskGuard::new();
    guard.push(task.abort_handle());
    tokio::time::timeout(masque_startup_timeout(), ready_rx).await.map_err(|_| AetherError::Masque("native startup timeout".into()))?.map_err(|_| AetherError::Masque("native startup closed".into()))?;
    while let Ok(a) = addr_rx.try_recv() { if let IpAddr::V4(v) = a.ip { ipv4 = v; } }
    let tun = open_tun(mtu)?;
    address(ipv4)?;
    command(&["-4", "route", "replace", "default", "dev", "tun0", "metric", "10", "table", "200"])?;
    log::info!("[native-tun] ready: tun0 IPv4 {ipv4} MTU {mtu}");
    let watchdog = watch();
    tokio::pin!(watchdog);
    let mut buf = vec![0u8; 65536];
    loop {
        tokio::select! {
            _ = &mut watchdog => return Err(AetherError::Masque("native watchdog failed".into())),
            r = &mut task => return r.map_err(|e| AetherError::Masque(e.to_string()))?,
            a = addr_rx.recv() => { match a { Some(a) => if let IpAddr::V4(v) = a.ip { if v != ipv4 { address(v)?; ipv4 = v; } }, None => return Err(AetherError::Masque("address channel closed".into())) } },
            p = inbound_rx.recv() => { match p { Some(p) => if p.first().map(|b| b >> 4) == Some(4) { write_packet(&tun, &p).await?; }, None => return Err(AetherError::Masque("inbound channel closed".into())) } },
            n = read_packet(&tun, &mut buf) => { let n = n?; if n == 0 { return Err(AetherError::Masque("TUN EOF".into())); } if buf[0] >> 4 == 4 { match outbound_tx.try_send(buf[..n].to_vec()) { Ok(()) | Err(tokio::sync::mpsc::error::TrySendError::Full(_)) => {}, Err(_) => return Err(AetherError::Masque("outbound channel closed".into())) } } }
        }
    }
}

fn seconds(key: &str, default: u64) -> u64 {
    crate::settings::var(key).ok().and_then(|v| v.parse().ok()).unwrap_or(default).clamp(1, 3600)
}
async fn watch() {
    if crate::settings::var("AETHER_WATCHDOG").as_deref() == Ok("0") {
        std::future::pending::<()>().await;
    }
    let host = crate::settings::var("AETHER_WATCHDOG_HOST").unwrap_or_else(|_| "172.16.0.1".into());
    let backup = crate::settings::var("AETHER_WATCHDOG_BACKUP").unwrap_or_default();
    let timeout = seconds("AETHER_WATCHDOG_TIMEOUT", 2).to_string();
    let interval = std::time::Duration::from_secs(seconds("AETHER_WATCHDOG_INTERVAL", 5));
    let limit = seconds("AETHER_WATCHDOG_FAILURES", 3);
    tokio::time::sleep(std::time::Duration::from_secs(seconds("AETHER_WATCHDOG_GRACE", 15))).await;
    let mut failures = 0;
    loop {
        let mut healthy = false;
        for target in [&host, &backup] {
            if target.parse::<std::net::Ipv4Addr>().is_err() { continue; }
            let result = tokio::process::Command::new("ping")
                .args(["-4", "-I", "tun0", "-c", "1", "-W", timeout.as_str(), target.as_str()])
                .kill_on_drop(true).output().await;
            if result.is_ok_and(|r| r.status.success()) { healthy = true; break; }
        }
        if healthy { failures = 0; } else {
            failures += 1;
            log::warn!("[native-watchdog] failure {failures}/{limit}");
            if failures >= limit { return; }
        }
        tokio::time::sleep(interval).await;
    }
}

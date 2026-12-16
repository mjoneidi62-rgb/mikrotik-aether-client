from pathlib import Path
import shutil
root = Path('upstream/aether/src/modes')
p = root/'mod.rs'
s = p.read_text(); assert 'pub mod masque;' in s
p.write_text(s.replace('pub mod masque;', 'pub mod masque;\n#[cfg(target_os = "linux")]\nmod native_tun;',1))
p = root/'masque.rs'; s = p.read_text(); start = s.index('pub(crate) async fn run_masque_tunnel('); pos = s.index('    let h2 = masque_h2::enabled();',start)
s = s[:pos]+'''    #[cfg(target_os = "linux")]
    if crate::settings::var("AETHER_NATIVE_TUN").ok().as_deref() == Some("1") {
        if crate::handoff::via().is_some() {
            return Err(AetherError::Masque("native alpha does not support handshake handoff".into()));
        }
        return super::native_tun::run(identity, peer, ech, noize).await;
    }
'''+s[pos:]; p.write_text(s)
shutil.copyfile('native_tun3.rs',root/'native_tun.rs')
# Native recovery: reuse upstream IP-level cooldown, do not forgive on empty scans.
p = root/'masque.rs'; s=p.read_text()
s=s.replace('    let mut strikes = GatewayStrikes::default();','    let mut strikes = GatewayStrikes::default();\n    let mut scan_backoff = 2u64;')
s=s.replace('                            strikes.forgive();\n                            tokio::time::sleep(masque_reconnect_delay()).await;', '''                            if crate::settings::flag("AETHER_NATIVE_TUN") {
                                if crate::settings::var("AETHER_TRANSPORT").as_deref() == Ok("auto") {
                                    crate::settings::set("AETHER_MASQUE_HTTP2", if masque_h2::enabled() { "0" } else { "1" });
                                }
                                tokio::time::sleep(std::time::Duration::from_secs(scan_backoff)).await;
                                scan_backoff = (scan_backoff * 2).min(60);
                            } else {
                                strikes.forgive();
                                tokio::time::sleep(masque_reconnect_delay()).await;
                            }''')
s=s.replace('        log::info!("[+] using cloudflare edge {peer}");','        scan_backoff = 2;\n        log::info!("[+] using cloudflare edge {peer}");',1)
s=s.replace('        strikes.ended(started.elapsed());','''        strikes.ended(started.elapsed());
        if forced.is_none() && matches!(&ended, Err(AetherError::Masque(msg)) if msg == "native watchdog failed") {
            let ttl = crate::settings::var("AETHER_PEER_BLACKLIST_TTL").ok().and_then(|v| v.parse::<u64>().ok()).unwrap_or(300).clamp(1, 3600);
            strikes.in_a_row = MASQUE_GATEWAY_STRIKES;
            strikes.give_up(Instant::now(), std::time::Duration::from_secs(ttl));
            last_good_peer = None;
            let _ = std::fs::remove_file(&lastconn_path);
            log::warn!("[native-watchdog] resting IP {} for {ttl}s; rescanning", peer.ip());
            if crate::settings::var("AETHER_TRANSPORT").as_deref() == Ok("auto") {
                crate::settings::set("AETHER_MASQUE_HTTP2", if masque_h2::enabled() { "0" } else { "1" });
            }
        }''',1)
p.write_text(s)
p=root.parent/'prober.rs'; s=p.read_text(); needle='    if !team && !crate::masque_h2::enabled() {'
assert needle in s
s=s.replace(needle,'''    let range_mode = crate::settings::var("AETHER_SCAN_RANGE").unwrap_or_else(|_| "default".into());
    if crate::settings::flag("AETHER_NATIVE_TUN") && effective_ip.want_v4() && range_mode != "default" {
        let ranges: Vec<String> = match range_mode.as_str() {
            "full" => vec!["162.159.198.0/24".into(), "162.159.199.0/24".into()],
            "extended" => MASQUE_CIDRS_V4.iter().map(|s| s.to_string()).collect(),
            "custom" => std::fs::read_to_string("/data/masque-ranges.txt").unwrap_or_default().lines().map(|s| s.split('#').next().unwrap_or("").trim().to_string()).filter(|s| !s.is_empty()).take(32).collect(),
            _ => Vec::new(),
        };
        if range_mode == "custom" { candidates.clear(); }
        let mut seen: HashSet<_> = candidates.iter().copied().collect();
        for range in ranges {
            for address in enumerate_cidr_v4(&range) {
                for &port in &probe.ports {
                    let candidate = (IpAddr::V4(address), port);
                    if seen.insert(candidate) { candidates.push(candidate); }
                }
            }
        }
    }
    if !team && !crate::masque_h2::enabled() && range_mode == "default" {''',1);p.write_text(s)

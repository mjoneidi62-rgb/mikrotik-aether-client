# Native Alpha 3 — experimental

Upload all files preserving paths. Run Build Native Alpha 3 for arm64 first. Separate filenames preserve Alpha 2.
Use default entrypoint, empty CMD, existing /data mount. Stop Alpha 2 before reusing its interface or data.

ENV: AETHER_TRANSPORT=h2|h3|auto (default h3); AETHER_SCAN_MODE=turbo|balanced|thorough|verified|ironclad; AETHER_SCAN_RANGE=default|full|extended|custom. Custom reads /data/masque-ranges.txt (IPv4 CIDRs, max 32 lines, prefixes /20 or narrower; /31 yields no hosts). Full/extended append to default candidates. Extended endpoints are experimental.
AETHER_WATCHDOG=0 disables; HOST=172.16.0.1, BACKUP optional IPv4 (full names AETHER_WATCHDOG_HOST and AETHER_WATCHDOG_BACKUP). INTERVAL=5, TIMEOUT=2, FAILURES=3, GRACE=15 (all prefixed AETHER_WATCHDOG_). AETHER_PEER_BLACKLIST_TTL=300. Watchdog checks via ping bound to tun0, with output-interface routing rule. Forced AETHER_PEER remains strict; unset it and AETHER_MASQUE_H2_PEER for automatic recovery. Blacklist uses upstream IP-level cooldown across ports and transports, not tuple-level. Auto starts H3 and changes on watchdog failure or failed scan. No pre-use multi-ping gate yet. Backoff on failed scans 2–60s. No Rust compilation or live testing performed locally.

Test: check tun0 and table 200, ping, HTTPS warp trace, stop/start three times. Verify watchdog by temporarily using an unreachable watchdog target in a test instance; restore it afterwards. Check that forwarding fails closed during recovery. Do not deploy to production before tests pass.

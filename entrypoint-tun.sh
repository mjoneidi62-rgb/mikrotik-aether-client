#!/bin/sh

set -eu

TUN_ENABLE="${TUN_ENABLE:-1}"
TUN_MTU="${TUN_MTU:-1400}"
TUN_TABLE="${TUN_TABLE:-200}"
SOCKS_PORT="${SOCKS_PORT:-1819}"
TUN_LOG_LEVEL="${TUN_LOG_LEVEL:-info}"

AETHER_PID=""
HEV_PID=""

log() {
    echo "[aether-tun] $*"
}

cleanup() {
    log "Stopping services"

    if [ -n "$HEV_PID" ]; then
        kill "$HEV_PID" 2>/dev/null || true
    fi

    if [ -n "$AETHER_PID" ]; then
        kill "$AETHER_PID" 2>/dev/null || true
    fi

    wait 2>/dev/null || true
}

trap 'cleanup; exit 0' TERM INT
trap cleanup EXIT

mkdir -p /data
cd /data

if [ "$#" -eq 0 ]; then
    set -- \
        --masque \
        --h3 \
        --turbo \
        -4 \
        --bind "0.0.0.0:${SOCKS_PORT}" \
        --http-proxy 0.0.0.0:1820 \
        --quick-reconnect \
        --stats
fi

if [ "$TUN_ENABLE" = "0" ]; then
    log "Proxy-only mode"
    exec /usr/local/bin/aether "$@"
fi

WAN_IF="${WAN_IF:-$(ip -4 route show default | awk 'NR==1 {print $5}')}"

if [ -z "$WAN_IF" ]; then
    log "ERROR: Cannot detect WAN interface"
    exit 1
fi

log "WAN interface: $WAN_IF"

test -c /dev/net/tun

# Enable forwarding
echo 1 > /proc/sys/net/ipv4/ip_forward

# Disable reverse path filtering
echo 0 > /proc/sys/net/ipv4/conf/all/rp_filter
echo 0 > /proc/sys/net/ipv4/conf/default/rp_filter
echo 0 > "/proc/sys/net/ipv4/conf/$WAN_IF/rp_filter"

# Fail-closed forwarding policy
iptables -P FORWARD DROP
iptables -F FORWARD

iptables -A FORWARD \
    -i "$WAN_IF" -o tun0 -j ACCEPT

iptables -A FORWARD \
    -i tun0 -o "$WAN_IF" -j ACCEPT

# IPv6 forwarding is disabled in this release
ip6tables -P FORWARD DROP

# Avoid TCP MTU problems
iptables -t mangle -A FORWARD \
    -o tun0 -p tcp \
    --tcp-flags SYN,RST SYN \
    -j TCPMSS --clamp-mss-to-pmtu

# Persistent blackhole fallback
ip route replace blackhole default \
    metric 32767 table "$TUN_TABLE"

# Only forwarded traffic uses TUN
ip rule del pref 1000 2>/dev/null || true

ip rule add pref 1000 \
    iif "$WAN_IF" lookup "$TUN_TABLE"

log "Kill switch configured"

# Generate HEV configuration
cat > /tmp/hev.yml <<EOF
tunnel:
  name: tun0
  mtu: ${TUN_MTU}
  multi-queue: false
  ipv4: 198.18.0.1
  icmp: 'off'

socks5:
  address: 127.0.0.1
  port: ${SOCKS_PORT}
  udp: 'udp'

misc:
  log-file: stderr
  log-level: ${TUN_LOG_LEVEL}
  connect-timeout: 10000
  tcp-read-write-timeout: 300000
  udp-read-write-timeout: 60000
EOF

log "Starting Aether"

/usr/local/bin/aether "$@" &
AETHER_PID=$!

log "Waiting for SOCKS5"

COUNT=0

until nc -z -w 1 127.0.0.1 "$SOCKS_PORT" \
    >/dev/null 2>&1
do
    kill -0 "$AETHER_PID" 2>/dev/null || exit 1

    COUNT=$((COUNT + 1))

    if [ "$COUNT" -ge 120 ]; then
        log "ERROR: SOCKS5 startup timeout"
        exit 1
    fi

    sleep 1
done

log "SOCKS5 listener ready"

log "Starting HEV SOCKS5 Tunnel"

/usr/local/bin/hev-socks5-tunnel /tmp/hev.yml &
HEV_PID=$!

COUNT=0

until ip link show tun0 >/dev/null 2>&1
do
    kill -0 "$HEV_PID" 2>/dev/null || exit 1

    COUNT=$((COUNT + 1))

    if [ "$COUNT" -ge 30 ]; then
        log "ERROR: TUN startup timeout"
        exit 1
    fi

    sleep 1
done

echo 0 > /proc/sys/net/ipv4/conf/tun0/rp_filter

ip route replace default dev tun0 \
    metric 10 table "$TUN_TABLE"

log "TUN gateway is ready"
log "MTU: $TUN_MTU"
log "Routing table: $TUN_TABLE"

while true
do
    if ! kill -0 "$AETHER_PID" 2>/dev/null; then
        log "ERROR: Aether stopped"
        exit 1
    fi

    if ! kill -0 "$HEV_PID" 2>/dev/null; then
        log "ERROR: HEV stopped"
        exit 1
    fi

    sleep 2
done

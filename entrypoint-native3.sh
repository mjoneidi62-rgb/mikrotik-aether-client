#!/bin/sh
set -eu
if ! iptables -L -n >/dev/null 2>&1 || ! iptables -t nat -L -n >/dev/null 2>&1 || ! ip6tables -L -n >/dev/null 2>&1; then
    iptables-legacy -L -n >/dev/null
    iptables-legacy -t nat -L -n >/dev/null
    ip6tables-legacy -L -n >/dev/null
    ln -sf /usr/sbin/iptables-legacy /usr/sbin/iptables
    ln -sf /usr/sbin/ip6tables-legacy /usr/sbin/ip6tables
fi
case "${AETHER_TRANSPORT:-h3}" in
    h2) transport=--h2 ;;
    h3|auto) transport=--h3 ;;
    *) echo 'AETHER_TRANSPORT must be h2, h3 or auto' >&2; exit 1 ;;
esac
WAN=$(ip -4 route show default | awk 'NR==1 {print $5}')
test -n "$WAN"
test -c /dev/net/tun
iptables -P FORWARD DROP
iptables -F FORWARD
ip6tables -P FORWARD DROP
iptables -A FORWARD -i "$WAN" -o tun0 -j ACCEPT
iptables -A FORWARD -i tun0 -o "$WAN" -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
while iptables -t nat -D POSTROUTING -o tun0 -j MASQUERADE 2>/dev/null; do :; done
iptables -t nat -A POSTROUTING -o tun0 -j MASQUERADE
while iptables -t mangle -D FORWARD -o tun0 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu 2>/dev/null; do :; done
iptables -t mangle -A FORWARD -o tun0 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
ip -4 route replace blackhole default metric 32767 table 200
while ip -4 rule del pref 1000 iif "$WAN" lookup 200 2>/dev/null; do :; done
ip -4 rule add pref 1000 iif "$WAN" lookup 200
for i in all default "$WAN"; do echo 0 > "/proc/sys/net/ipv4/conf/$i/rp_filter"; done
echo 1 > /proc/sys/net/ipv4/ip_forward
while ip -4 rule del pref 1001 oif tun0 lookup 200 2>/dev/null; do :; done
ip -4 rule add pref 1001 oif tun0 lookup 200
export AETHER_NATIVE_TUN=1
case "${AETHER_SCAN_MODE:-turbo}" in
 turbo|balanced|thorough|verified|ironclad) ;;
 *) echo "Invalid scan mode" >&2; exit 1 ;;
esac
export AETHER_MASQUE_MTU="${AETHER_MASQUE_MTU:-1280}"
cd /data
if [ "$#" -eq 0 ]; then
    set -- --masque "$transport" "--${AETHER_SCAN_MODE:-turbo}" -4 --quick-reconnect --stats --bind 127.0.0.1:1819
fi
exec /usr/local/bin/aether "$@"

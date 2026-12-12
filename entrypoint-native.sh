#!/bin/sh
set -eu
WAN=$(ip -4 route show default | awk 'NR==1 {print $5}')
test -n "$WAN"
test -c /dev/net/tun
iptables -P FORWARD DROP
iptables -F FORWARD
ip6tables -P FORWARD DROP
iptables -A FORWARD -i "$WAN" -o tun0 -j ACCEPT
iptables -A FORWARD -i tun0 -o "$WAN" -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -t nat -A POSTROUTING -o tun0 -j MASQUERADE
iptables -t mangle -A FORWARD -o tun0 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
ip -4 route replace blackhole default metric 32767 table 200
ip -4 rule add pref 1000 iif "$WAN" lookup 200
for i in all default "$WAN"; do echo 0 > "/proc/sys/net/ipv4/conf/$i/rp_filter"; done
echo 1 > /proc/sys/net/ipv4/ip_forward
export AETHER_NATIVE_TUN=1 AETHER_MASQUE_MTU=1280
cd /data
exec /usr/local/bin/aether --masque --h3 --turbo -4 --quick-reconnect --stats --bind 127.0.0.1:1819

#!/usr/bin/env bash
# Run each backend in its own disposable network namespace. A failed
# probe is never reported as a successful router validation.
set -euo pipefail
image=${1:?image}
report=${2:?report file}
mkdir -p "$(dirname "$report")"
: > "$report"
for backend in default legacy; do
  echo "=== backend: $backend ===" | tee -a "$report"
  # Use an independently created container for every attempt.
  if docker run --rm -i --platform linux/arm/v7 --network none \
      --cap-add NET_ADMIN --entrypoint /bin/sh "$image" -euxs -- "$backend" 2>&1 <<'SH' | tee -a "$report"
case "$1" in
  default) ipt=iptables; ip6t=ip6tables ;;
  legacy) ipt=iptables-legacy; ip6t=ip6tables-legacy ;;
  *) exit 2 ;;
esac
"$ipt" -L -n
"$ipt" -t nat -L -n
"$ip6t" -L -n
"$ipt" -P FORWARD DROP
"$ip6t" -P FORWARD DROP
ip link add testwan type dummy
ip link add tun0 type dummy
"$ipt" -A FORWARD -i testwan -o tun0 -j ACCEPT
"$ipt" -A FORWARD -i tun0 -o testwan -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
"$ipt" -t nat -A POSTROUTING -o tun0 -j MASQUERADE
"$ipt" -t mangle -A FORWARD -o tun0 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
ip -4 route replace blackhole default metric 32767 table 200
ip -4 rule add pref 1000 iif testwan lookup 200
ip -4 rule add pref 1001 oif tun0 lookup 200
ip -4 route show table 200
ip -4 rule show
ping -4 -I lo -c 1 -W 2 127.0.0.1
"$ipt" -S FORWARD
"$ipt" -t nat -S
"$ipt" -t mangle -S
SH
  then
    echo "PASS: $backend (CI namespace only)" | tee -a "$report"
    exit 0
  else
    echo "FAIL: $backend" | tee -a "$report"
  fi
done
echo 'NOT VALIDATED: both CI backends failed; inspect log; RouterOS test is still required.' | tee -a "$report"
exit 3

#!/bin/sh
# Read-only sampling; no files written, percentage of a single CPU core.
set -eu
delay=${1:-5}
case "$delay" in ''|*[!0-9]*) echo "usage: aether-cpu-sample [seconds]" >&2; exit 2;; esac
[ "$delay" -ge 1 ] && [ "$delay" -le 60 ]
set -- $(pidof aether)
[ "$#" -eq 1 ] || { echo "Expected exactly one running aether process" >&2; exit 1; }
pid=$1
snapshot() {
    awk '/^cpu /{sum=0; for(i=2;i<=9;i++) sum+=$i; print "CPU",sum}
         /^cpu[0-9]+ /{n++} END{print "CORES",n+0}' /proc/stat
    for f in /proc/"$pid"/task/*/stat; do
        [ -r "$f" ] || continue
        awk '{s=$0; sub(/^.*\) /,"",s); split(s,a," "); print "T",$1,a[12]+a[13]}' "$f" 2>/dev/null || :
    done
}
before=$(snapshot)
echo "PID=$pid sample_seconds=$delay"
ip -s link show dev tun0 || :
sleep "$delay"
after=$(snapshot)
printf '%s\nEND_FIRST\n%s\n' "$before" "$after" | awk '
    $1=="END_FIRST"{second=1; next}
    $1=="CPU"{if(second) total=$2-base; else base=$2; next}
    $1=="CORES"{if(second) cores=$2; next}
    $1=="T"&&!second{old[$2]=$3;next}
    $1=="T"&&second&&($2 in old){d=$3-old[$2]; if(d>=0){delta[$2]=d; sum+=d}}
    END{if(total<=0||cores<=0){print "CPU accounting unavailable";exit 1}
        for(t in delta) printf "TID %s: %.1f%% of one core\n",t,100*cores*delta[t]/total
        printf "Total sampled threads: %.1f%% of one core (100%% = one core)\n",100*cores*sum/total}'
ip -s link show dev tun0 || :

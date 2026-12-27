#!/bin/sh
# Fail closed: only the confirmed IPQ5018 CPU fingerprint and 32-bit auxv.
set -eu
cpuinfo=${1:-/proc/cpuinfo}
auxv=${2:-/proc/self/auxv}
awk '
  /^processor[[:space:]]*:/ {cores++}
  /^CPU implementer[[:space:]]*:/ {impl++; if(tolower($NF)!="0x51") bad=1}
  /^CPU part[[:space:]]*:/ {parts++; if(tolower($NF)!="0x801") bad=1}
  /^Hardware[[:space:]]*:/ {hw++; if($NF!="IPQ5018") bad=1}
  /^Features[[:space:]]*:/ {
     features++; neon=0; vfp4=0;
     for(i=2;i<=NF;i++){if($i=="neon")neon=1;if($i=="vfpv4")vfp4=1}
     if(!neon||!vfp4)bad=1
  }
  END{exit !(cores>0 && impl==cores && parts==cores && features==cores && hw==1 && !bad)}
' "$cpuinfo" || {
    echo 'IPQ5018 CPU fingerprint required; use generic ARMv7 Lite instead.' >&2
    exit 1
}
# ARM32 ELF auxiliary vector: pairs of unsigned 32-bit integers.
# AT_HWCAP=16, AT_HWCAP2=26.
# Read od process auxv (same 32-bit ABI / OS capabilities as Aether).
od -An -v -tu4 "$auxv" | awk '
function bit(n,b){return int(n/b)%2}
{
 for(i=1;i<=NF;i++){
    if(!pending){key=$i; pending=1; continue}
    value=$i; pending=0
    if(key==16){h=value; seenh=1}
    if(key==26){h2=value; seenh2=1}
    if(key==0){terminated=1;break}
 }
 if(terminated)exit
}
END {
    if(!seenh || !seenh2 || !terminated || pending ||
       !bit(h,4096) || !bit(h,65536) || !bit(h,524288) ||
       !bit(h2,1) || !bit(h2,2) || !bit(h2,4) || !bit(h2,8) || !bit(h2,16)){
        print "IPQ5018 guard: required ARM32 HWCAP/HWCAP2 flags not exposed" > "/dev/stderr";exit 1
    }
    printf "IPQ5018: ARM32 HWCAP=%u HWCAP2=%u; NEON, VFPv4, VFPD32, AES, PMULL, SHA1, SHA2, CRC32 confirmed\n",h,h2
}' || { echo 'Use generic ARMv7 Lite; do not bypass the guard.' >&2; exit 1; }

#!/bin/sh
# Runs inside the original Debian ARMv7 image, never on a router.
set -eu
export LC_ALL=C
test "$(dpkg --print-architecture)" = armhf
BIN=/usr/local/bin/aether
ENTRY=/usr/local/bin/entrypoint-native.sh
test -x "$BIN"
test -x "$ENTRY"
mkdir -p /out/usr/local/bin /out/usr/share/aether-lite
cp -p "$BIN" "$ENTRY" /out/usr/local/bin/
sha256sum "$BIN" "$ENTRY" > /out/usr/share/aether-lite/original-sha256.txt
report=/out/usr/share/aether-lite/ldd.txt
rc=0
ldd "$BIN" > "$report" 2>&1 || rc=$?
if grep -Eq 'not a dynamic executable|statically linked' "$report"; then
    cat "$report"
elif [ "$rc" -eq 0 ]; then
    cat "$report"
    if grep -q 'not found' "$report"; then
        echo 'Missing shared library in source image' >&2
        exit 1
    fi
    # ldd includes the complete ELF DT_NEEDED closure including interpreter.
    awk '{for(i=1;i<=NF;i++) if ($i ~ /^\//) print $i}' "$report" | sort -u > /tmp/aether-libs
    test -s /tmp/aether-libs
    while IFS= read -r lib; do
        case "$lib" in
            /lib/*|/usr/lib/*|/lib64/*) ;;
            *) echo "Unexpected library path: $lib" >&2; exit 1 ;;
        esac
        test -f "$lib"
        mkdir -p "/out$(dirname "$lib")"
        # Dereference symlinks but keep the precise SONAME path requested by ldd.
        cp -Lp "$lib" "/out$lib"
    done < /tmp/aether-libs
    test -f /out/lib/ld-linux-armhf.so.3
    # NSS DNS/file modules can be loaded dynamically; include if present.
    for lib in /lib/arm-linux-gnueabihf/libnss_files.so.2 /lib/arm-linux-gnueabihf/libnss_dns.so.2; do
        if [ -f "$lib" ]; then
            mkdir -p "/out$(dirname "$lib")"
            cp -Lp "$lib" "/out$lib"
        fi
    done
    # Retain OpenSSL provider modules/config if OpenSSL is actually dynamically linked.
    if grep -q '/libcrypto\.so' "$report"; then
        if [ -d /usr/lib/arm-linux-gnueabihf/ossl-modules ]; then
            mkdir -p /out/usr/lib/arm-linux-gnueabihf
            cp -a /usr/lib/arm-linux-gnueabihf/ossl-modules /out/usr/lib/arm-linux-gnueabihf/
        fi
        if [ -f /etc/ssl/openssl.cnf ]; then
            mkdir -p /out/etc/ssl
            cp -p /etc/ssl/openssl.cnf /out/etc/ssl/
        fi
    fi
else
    cat "$report" >&2
    exit 1
fi
# Retain package provenance for source/license compliance and vulnerability review.
dpkg-query -W -f='${Package}\t${Version}\n' > /out/usr/share/aether-lite/debian-packages.tsv
for pkg in libc6 libgcc-s1 libstdc++6 libssl3t64 zlib1g; do
    f="/usr/share/doc/$pkg/copyright"
    if [ -f "$f" ]; then
        mkdir -p "/out/usr/share/doc/$pkg"
        cp -L "$f" "/out$f"
    fi
done
# Ensure copy was byte-identical.
test "$(sha256sum "$BIN" | cut -d' ' -f1)" = "$(sha256sum /out/usr/local/bin/aether | cut -d' ' -f1)"
test "$(sha256sum "$ENTRY" | cut -d' ' -f1)" = "$(sha256sum /out/usr/local/bin/entrypoint-native.sh | cut -d' ' -f1)"

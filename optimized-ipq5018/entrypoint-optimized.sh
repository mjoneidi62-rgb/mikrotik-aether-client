#!/bin/sh
set -eu
/usr/local/bin/aether-check-cpu
exec /usr/local/bin/entrypoint-native.sh "$@"

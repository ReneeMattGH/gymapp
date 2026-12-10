#!/bin/sh
# Fails a Release build that still points at a development origin.
#
# Debug builds keep http://localhost:8787 so the Simulator can reach the local
# server. Anything shipped must use the deployed HTTPS API instead.
set -eu

url="${FORMA_API_URL:-}"
channel="${FORMA_BUILD_CHANNEL:-}"

if [ "${CONFIGURATION:-}" != "Release" ] && [ "$channel" != "app-store" ]; then
  exit 0
fi

if [ -z "$url" ]; then
  echo "warning: FORMA_API_URL is empty for ${CONFIGURATION:-Release}. Accounts and Community will be unavailable in this build."
  exit 0
fi

case "$url" in
  https://*) ;;
  *)
    echo "error: FORMA_API_URL must use https in a release build, got: $url"
    exit 1
    ;;
esac

# Strip scheme, userinfo, path/query and port to inspect the host.
host=$(printf '%s' "$url" \
  | sed -E 's#^[A-Za-z][A-Za-z0-9+.-]*://##' \
  | sed -E 's#[/?#].*$##' \
  | sed -E 's#^[^@]*@##' \
  | sed -E 's#:[0-9]+$##')

case "$host" in
  localhost|127.*|::1|\[::1\]|10.*|192.168.*|169.254.*|*.local|0.0.0.0)
    echo "error: FORMA_API_URL points at a development host ($host). Use the deployed HTTPS origin."
    exit 1
    ;;
esac

case "$host" in
  172.1[6-9].*|172.2[0-9].*|172.3[0-1].*)
    echo "error: FORMA_API_URL points at a private LAN address ($host). Use the deployed HTTPS origin."
    exit 1
    ;;
esac

case "$url" in
  *:8787*)
    echo "error: FORMA_API_URL still uses the development port 8787. Use the deployed HTTPS origin."
    exit 1
    ;;
esac

exit 0

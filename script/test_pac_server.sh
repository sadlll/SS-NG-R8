#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'if [[ -n ${pid:-} ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi; rm -rf "$tmp"' EXIT
mkdir -p "$tmp/GCDWebServer" "$tmp/.ShadowsocksX-NG"
server=Pods/GCDWebServer/GCDWebServer
ln -s "$PWD/$server"/*/*.h "$tmp/GCDWebServer/"
xcrun swiftc -target "$(uname -m)-apple-macos14.0" -swift-version 5 -parse-as-library -whole-module-optimization \
  -module-name ShadowsocksX_NG -emit-objc-header-path "$tmp/ShadowsocksX_NG-Swift.h" \
  -emit-object LANPAC/*.swift ShadowsocksX-NG/PACServer.swift -o "$tmp/renderer.o"
xcrun clang -fobjc-arc -mmacosx-version-min=14.0 -include Cocoa/Cocoa.h \
  -I"$tmp" -I"$tmp/GCDWebServer" -IShadowsocksX-NG -Wno-deprecated-declarations \
  "$server"/*/*.m ShadowsocksX-NG/ProxyConfHelper.m Tests/PACServer/main.m \
  "$tmp/renderer.o" -L/usr/lib/swift -framework Cocoa -framework CFNetwork -framework SystemConfiguration -lz -o "$tmp/check"
pac="$tmp/.ShadowsocksX-NG/gfwlist.js"
cp ShadowsocksX-NG/abp.js "$tmp/"
echo '||shared.example' | base64 > "$tmp/.ShadowsocksX-NG/gfwlist.txt"
CFFIXED_USER_HOME="$tmp" "$tmp/check" "$tmp" > "$tmp/status" &
pid=$!
for _ in {1..50}; do
    grep -q ready "$tmp/status" && break
    kill -0 "$pid"
    sleep 0.1
done
grep -q ready "$tmp/status"
# Legacy wildcard preferences must not open the server while sharing is off.
address=$(ifconfig | awk '/inet / && $2 !~ /^127\./ {print $2; exit}')
if [[ -n "$address" ]] && curl --noproxy '*' -s --max-time 2 "http://$address:48090/lan.pac" >/dev/null; then
    echo "Unexpected remote PAC access" >&2
    exit 1
fi
fetch() {
    curl --noproxy '*' -fsS --max-time 3 -D "$tmp/headers" "http://127.0.0.1:48090/$1" > "$tmp/body"
    grep -qi '^Content-Type: application/x-ns-proxy-autoconfig' "$tmp/headers"
}
for domain in first second; do
    echo "||$domain.example" > "$tmp/.ShadowsocksX-NG/user-rule.txt"
    fetch lan.pac
    grep -Fq "||$domain.example" "$tmp/body"
    echo "||$domain-local.example" > "$tmp/.ShadowsocksX-NG/user-rule.txt"
    fetch proxy.pac
    grep -Fq "||$domain-local.example" "$tmp/body"
    grep -Fq "||shared.example" "$tmp/body"
    cmp "$pac" "$tmp/body"
    fetch lan.pac
    grep -Fq 'var proxy = "SOCKS5 127.0.0.1:50000; SOCKS 127.0.0.1:50000; DIRECT;"' "$tmp/body"
    fetch 'lan.pac?tailscale=1'
    grep -Fq 'mac.ts.net' "$tmp/body"
    fetch 'lan.pac?protocol=socks&port=65000'
    grep -qi '^Cache-Control: no-cache' "$tmp/headers"
    grep -Fq 'var proxy = "SOCKS 127.0.0.1:65000; DIRECT;"' "$tmp/body"
    grep -Fq "||$domain-local.example" "$tmp/body"
done
echo "PAC server checks passed"

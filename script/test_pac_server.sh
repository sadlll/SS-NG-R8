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
generate() {
    sed -e 's/__SOCKS5IP__/127.0.0.1/g' -e 's/__SOCKS5PORT__/1086/g' \
        -e "s/__RULES__/[\"||$1.example\"]/" ShadowsocksX-NG/abp.js > "$pac"
}
generate first
CFFIXED_USER_HOME="$tmp" "$tmp/check" "$tmp" > "$tmp/status" &
pid=$!
for _ in {1..50}; do
    grep -q ready "$tmp/status" && break
    kill -0 "$pid"
    sleep 0.1
done
grep -q ready "$tmp/status"
fetch() {
    curl --noproxy '*' -fsS --max-time 3 -D "$tmp/headers" "http://127.0.0.1:48090/$1" > "$tmp/body"
    grep -qi '^Content-Type: application/x-ns-proxy-autoconfig' "$tmp/headers"
}
for domain in first second; do
    generate "$domain"
    fetch proxy.pac
    cmp "$pac" "$tmp/body"
    fetch lan.pac
    grep -Fq 'var proxy = "SOCKS5 127.0.0.1:50000; SOCKS 127.0.0.1:50000; DIRECT;"' "$tmp/body"
    fetch 'lan.pac?tailscale=1'
    grep -Fq 'mac.ts.net' "$tmp/body"
    fetch 'lan.pac?protocol=socks&port=65000'
    grep -qi '^Cache-Control: no-cache' "$tmp/headers"
    grep -Fq 'var proxy = "SOCKS 127.0.0.1:65000; DIRECT;"' "$tmp/body"
    grep -Fq "||$domain.example" "$tmp/body"
done
echo "PAC server checks passed"

#!/usr/bin/env bash
# Smoke test for the App Store flavor (GGS-234): the sandbox is on for the app and the bridge,
# the database lands in the app's container, the MCP server answers, and the sandboxed bridge
# reaches it. Quit any running Margin first; this one shares its bundle ID.
#
#   scripts/smoke-appstore.sh path/to/Margin.app
set -uo pipefail
app="${1:?usage: smoke-appstore.sh path/to/Margin.app}"
# open needs a full path; a relative one is looked up as an app name.
app="$(cd "$(dirname "$app")" && pwd)/$(basename "$app")"
bridge="$app/Contents/MacOS/margin-mcp"
container="$HOME/Library/Containers/studio.ggrainger.margin/Data"
failures=0
pass() { echo "  ✔ $1"; }
fail() { echo "  ✘ $1"; failures=$((failures + 1)); }

if pgrep -f "Margin.app/Contents/MacOS/Margin$" >/dev/null; then
  echo "Margin is running. Quit it first: the sandboxed build shares its bundle ID." >&2
  exit 64
fi

echo "Entitlements"
for target in "$app" "$bridge"; do
  name="$(basename "$target")"
  ents="$(codesign -d --entitlements - --xml "$target" 2>/dev/null)"
  [[ "$ents" == *com.apple.security.app-sandbox* ]] && pass "$name is sandboxed" || fail "$name isn't sandboxed"
done
ents="$(codesign -d --entitlements - --xml "$app" 2>/dev/null)"
[[ "$ents" == *network.server* ]] && pass "Margin may listen (network.server)" || fail "Margin lacks network.server"
ents="$(codesign -d --entitlements - --xml "$bridge" 2>/dev/null)"
[[ "$ents" == *network.client* ]] && pass "margin-mcp may connect (network.client)" || fail "margin-mcp lacks network.client"
[[ -f "$app/Contents/Resources/PrivacyInfo.xcprivacy" ]] && pass "Privacy manifest is in the app" \
  || fail "No PrivacyInfo.xcprivacy in the app"
[[ -f "$app/Contents/Resources/Acknowledgements.txt" ]] && pass "Open-source licenses are in the app" \
  || fail "No Acknowledgements.txt in the app"

echo "Running"
open "$app"
port=""
for _ in $(seq 1 20); do
  sleep 0.5
  port="$(defaults read "$container/Library/Preferences/studio.ggrainger.margin" mcp.port 2>/dev/null || true)"
  [[ -n "$port" ]] && break
done
if [[ -n "$port" ]]; then pass "Server started on 127.0.0.1:$port (saved in the container)"
else fail "Server never wrote its port in the container"; port=7337; fi

[[ -f "$container/Library/Application Support/Margin/margin.sqlite" ]] \
  && pass "Database is in the container" || fail "No database in the container"

status="$(curl -s -o /dev/null -w '%{http_code}' -X POST "http://127.0.0.1:$port/mcp" \
  -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"ping"}')"
[[ "$status" == 401 ]] && pass "Server answers and wants a token (401)" || fail "Server said $status, not 401"

reply="$(echo '{"jsonrpc":"2.0","id":1,"method":"ping"}' | "$bridge" --token smoke-test --port "$port" 2>&1)"
if [[ "$reply" == *"isn't running"* || -z "$reply" ]]; then
  fail "Sandboxed margin-mcp couldn't reach the server: ${reply:-no reply}"
else
  pass "Sandboxed margin-mcp reached the server (it refused the made-up token, as it should)"
fi

pkill -TERM -f "$app/Contents/MacOS/Margin" 2>/dev/null
echo
if ((failures == 0)); then echo "Sandboxed build passes."; else echo "$failures check(s) failed."; exit 1; fi

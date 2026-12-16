#!/usr/bin/env bash
set -euo pipefail
BIN="${1:?native binary}"
shift
BIN_ARGS=("$@")
JDBC_URL="${SPIKE_JDBC_URL:-}"
JDBC_USER="${SPIKE_JDBC_USER:-spike}"
JDBC_PASS="${SPIKE_JDBC_PASS:-spike}"
HTTP_URL="${SPIKE_HTTP_URL:-https://example.com}"

req() {
  local id="$1" method="$2" params="$3"
  printf '{"jsonrpc":"2.0","id":%s,"method":"%s","params":%s}\n' "$id" "$method" "$params"
}
call_tool() {
  local id="$1" name="$2" args="$3"
  req "$id" "tools/call" "{\"name\":\"$name\",\"arguments\":$args}"
}

{
  req 1 initialize '{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"spike","version":"0"}}'
  printf '{"jsonrpc":"2.0","method":"notifications/initialized"}\n'
  req 2 tools/list '{}'
  call_tool 3 httpGet "{\"url\":\"$HTTP_URL\"}"
  call_tool 4 jwtValid '{"mode":"valid"}'
  call_tool 5 jwtValid '{"mode":"expired"}'
  call_tool 6 jwtInvalid '{"kind":"alg_none"}'
  call_tool 7 jwtInvalid '{"kind":"tampered"}'
  call_tool 8 jwtInvalid '{"kind":"malformed"}'
  if [[ -n "$JDBC_URL" ]]; then
    call_tool 9 dbSelect1 "{\"jdbcUrl\":\"$JDBC_URL\",\"user\":\"$JDBC_USER\",\"password\":\"$JDBC_PASS\"}"
  fi
} | "$BIN" "${BIN_ARGS[@]}" 2>spike-stderr.log | tee spike-stdout.jsonl

echo "--- stderr (first 40 lines) ---"
head -40 spike-stderr.log || true
echo "--- stdout line count ---"
wc -l spike-stdout.jsonl
if grep -v '^{' spike-stdout.jsonl >/dev/null; then
  echo "WARN: non-JSON line on stdout" >&2
fi

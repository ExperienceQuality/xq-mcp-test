#!/usr/bin/env bash
set -euo pipefail
BIN="${1:?native binary}"
shift
BIN_ARGS=("$@")
JDBC_URL="${SPIKE_JDBC_URL:-}"
JDBC_USER="${SPIKE_JDBC_USER:-spike}"
JDBC_PASS="${SPIKE_JDBC_PASS:-spike}"
HTTP_URL="${SPIKE_HTTP_URL:-https://example.com}"

: > spike-stdout.jsonl
: > spike-stderr.log

# Keep stdin open: Quarkus MCP stdio shuts down on EOF before worker tools finish.
coproc MCP { "$BIN" "${BIN_ARGS[@]}" 2>spike-stderr.log; }
MCP_IN=${MCP[1]}
MCP_OUT=${MCP[0]}

send() {
  printf '%s\n' "$1" >&"$MCP_IN"
}

recv_id() {
  local want="$1" line
  while IFS= read -r -t 60 line <&"$MCP_OUT"; do
    printf '%s\n' "$line" | tee -a spike-stdout.jsonl >/dev/null
    # notifications have no id
    if printf '%s' "$line" | grep -q "\"id\":${want}[,}]"; then
      printf '%s\n' "$line"
      return 0
    fi
  done
  echo "timeout waiting for id=$want" >&2
  return 1
}

assert_ok() {
  local line="$1" label="$2"
  if printf '%s' "$line" | grep -q '"error"'; then
    echo "FAIL $label: $line" >&2
    return 1
  fi
  if printf '%s' "$line" | grep -q '"isError"[[:space:]]*:[[:space:]]*true'; then
    echo "FAIL $label (isError): $line" >&2
    return 1
  fi
  echo "PASS $label"
}

send '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"spike","version":"0"}}}'
assert_ok "$(recv_id 1)" initialize

send '{"jsonrpc":"2.0","method":"notifications/initialized"}'
# no response expected

send '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
assert_ok "$(recv_id 2)" tools/list

send "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"httpGet\",\"arguments\":{\"url\":\"$HTTP_URL\"}}}"
assert_ok "$(recv_id 3)" httpGet

send '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"jwtValid","arguments":{"mode":"valid"}}}'
assert_ok "$(recv_id 4)" jwtValid

send '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"jwtValid","arguments":{"mode":"expired"}}}'
assert_ok "$(recv_id 5)" jwtValid-expired

send '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"jwtInvalid","arguments":{"kind":"alg_none"}}}'
assert_ok "$(recv_id 6)" jwtInvalid-alg_none

send '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"jwtInvalid","arguments":{"kind":"tampered"}}}'
assert_ok "$(recv_id 7)" jwtInvalid-tampered

send '{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"jwtInvalid","arguments":{"kind":"malformed"}}}'
assert_ok "$(recv_id 8)" jwtInvalid-malformed

if [[ -n "$JDBC_URL" ]]; then
  send "{\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"tools/call\",\"params\":{\"name\":\"dbSelect1\",\"arguments\":{\"jdbcUrl\":\"$JDBC_URL\",\"user\":\"$JDBC_USER\",\"password\":\"$JDBC_PASS\"}}}"
  assert_ok "$(recv_id 9)" dbSelect1
fi

# Close stdin to shut down cleanly
exec {MCP_IN}>&-
wait "$MCP_PID" || true

echo "--- stderr (first 40 lines) ---"
head -40 spike-stderr.log || true
echo "--- stdout line count ---"
wc -l spike-stdout.jsonl
if grep -v '^{' spike-stdout.jsonl >/dev/null; then
  echo "WARN: non-JSON line on stdout" >&2
fi

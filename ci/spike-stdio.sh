#!/usr/bin/env bash
# Drive MCP STDIO with an open write-end so the server does not exit before tool calls finish.
set -euo pipefail
BIN="${1:?native binary}"
shift
BIN_ARGS=("$@")
JDBC_URL="${SPIKE_JDBC_URL:-}"
JDBC_USER="${SPIKE_JDBC_USER:-spike}"
JDBC_PASS="${SPIKE_JDBC_PASS:-spike}"
HTTP_URL="${SPIKE_HTTP_URL:-https://example.com}"

FIFO=$(mktemp -u)
mkfifo "$FIFO"
cleanup() {
  exec 3>&- 2>/dev/null || true
  rm -f "$FIFO"
}
trap cleanup EXIT

: > spike-stdout.jsonl
: > spike-stderr.log

"$BIN" "${BIN_ARGS[@]}" <"$FIFO" >>spike-stdout.jsonl 2>>spike-stderr.log &
BIN_PID=$!
exec 3>"$FIFO"

send() {
  printf '%s\n' "$1" >&3
}

wait_id() {
  local id="$1" tries=0
  while (( tries < 100 )); do
    if rg -q "\"id\":${id}[,}]" spike-stdout.jsonl 2>/dev/null; then
      return 0
    fi
    if ! kill -0 "$BIN_PID" 2>/dev/null; then
      echo "binary exited early" >&2
      return 1
    fi
    sleep 0.1
    tries=$((tries + 1))
  done
  echo "timeout waiting for id=$id" >&2
  return 1
}

send '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"spike","version":"0"}}}'
wait_id 1
send '{"jsonrpc":"2.0","method":"notifications/initialized"}'
send '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
wait_id 2
send "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"httpGet\",\"arguments\":{\"url\":\"$HTTP_URL\"}}}"
wait_id 3
send '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"jwtValid","arguments":{"mode":"valid"}}}'
wait_id 4
send '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"jwtValid","arguments":{"mode":"expired"}}}'
wait_id 5
send '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"jwtInvalid","arguments":{"kind":"alg_none"}}}'
wait_id 6
send '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"jwtInvalid","arguments":{"kind":"tampered"}}}'
wait_id 7
send '{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"jwtInvalid","arguments":{"kind":"malformed"}}}'
wait_id 8
if [[ -n "$JDBC_URL" ]]; then
  send "{\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"tools/call\",\"params\":{\"name\":\"dbSelect1\",\"arguments\":{\"jdbcUrl\":\"$JDBC_URL\",\"user\":\"$JDBC_USER\",\"password\":\"$JDBC_PASS\"}}}"
  wait_id 9
fi

# Close stdin → server exits
exec 3>&-
wait "$BIN_PID" || true

echo "--- stderr (first 40 lines) ---"
head -40 spike-stderr.log || true
echo "--- stdout ---"
cat spike-stdout.jsonl

# Fail if any tools/call returned JSON-RPC error
if rg -q '"error"' spike-stdout.jsonl; then
  echo "FAIL: JSON-RPC error in stdout" >&2
  exit 1
fi
# Expect structuredContent or result for tool ids 3+
if ! rg -q '"id":3' spike-stdout.jsonl; then
  echo "FAIL: missing httpGet response" >&2
  exit 1
fi
if grep -v '^{' spike-stdout.jsonl >/dev/null; then
  echo "WARN: non-JSON line on stdout" >&2
fi
echo "SMOKE_OK"

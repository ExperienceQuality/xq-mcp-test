#!/usr/bin/env bash
# Compatible with macOS bash 3.2 (no coproc) and Linux bash 5.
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

TMPDIR_SPIKE=$(mktemp -d)
IN_FIFO="$TMPDIR_SPIKE/in"
OUT_FIFO="$TMPDIR_SPIKE/out"
mkfifo "$IN_FIFO" "$OUT_FIFO"
cleanup() {
  if [[ -n "${BIN_PID:-}" ]]; then
    kill "$BIN_PID" 2>/dev/null || true
    wait "$BIN_PID" 2>/dev/null || true
  fi
  rm -rf "$TMPDIR_SPIKE"
}
trap cleanup EXIT

# Reader must open FIFO before writer blocks forever on some systems.
"$BIN" "${BIN_ARGS[@]}" <"$IN_FIFO" >"$OUT_FIFO" 2>spike-stderr.log &
BIN_PID=$!
exec 3>"$IN_FIFO"
exec 4<"$OUT_FIFO"

send() {
  printf '%s\n' "$1" >&3
}

recv_id() {
  local want="$1" line
  while IFS= read -r -t 60 line <&4; do
    printf '%s\n' "$line" >> spike-stdout.jsonl
    case "$line" in
      *"\"id\":${want},"*|*"\"id\":${want}"*}*)
        printf '%s\n' "$line"
        return 0
        ;;
    esac
  done
  echo "timeout waiting for id=$want" >&2
  return 1
}

assert_ok() {
  local line="$1" label="$2"
  case "$line" in
    *'"error"'*)
      echo "FAIL $label: $line" >&2
      return 1
      ;;
    *'"isError":true'*|*'\"isError\": true'*)
      echo "FAIL $label (isError): $line" >&2
      return 1
      ;;
  esac
  echo "PASS $label"
}

send '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"spike","version":"0"}}}'
assert_ok "$(recv_id 1)" initialize

send '{"jsonrpc":"2.0","method":"notifications/initialized"}'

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

exec 3>&-
wait "$BIN_PID" || true

echo "--- stderr (first 40 lines) ---"
head -40 spike-stderr.log || true
echo "--- stdout line count ---"
wc -l spike-stdout.jsonl

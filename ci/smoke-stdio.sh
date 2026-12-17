#!/usr/bin/env bash
# Usage: ci/smoke-stdio.sh <command> [args...]
# Keeps the MCP process stdin open until initialize + tools/list succeed
# (batch-pipe + EOF shuts Quarkus CDI before tool replies).
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "usage: $0 <command> [args...]" >&2
  exit 2
fi

python3 - "$@" <<'PY'
import json, subprocess, sys, time

cmd = sys.argv[1:]
proc = subprocess.Popen(
    cmd,
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
    universal_newlines=True,
    bufsize=1,
)
assert proc.stdin and proc.stdout and proc.stderr

def send(obj):
    proc.stdin.write(json.dumps(obj, separators=(",", ":")) + "\n")
    proc.stdin.flush()

def recv_id(want, timeout=30.0):
    deadline = time.time() + timeout
    while time.time() < deadline:
        line = proc.stdout.readline()
        if not line:
            raise SystemExit("EOF waiting for id=%s" % want)
        line = line.rstrip("\n")
        if not line:
            continue
        try:
            msg = json.loads(line)
        except ValueError:
            raise SystemExit("non-JSON on stdout: %r" % line)
        if msg.get("id") == want:
            return msg
    raise SystemExit("timeout waiting for id=%s" % want)

try:
    send({
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {
            "protocolVersion": "2025-06-18",
            "capabilities": {},
            "clientInfo": {"name": "smoke", "version": "0"},
        },
    })
    init = recv_id(1)
    if "error" in init:
        raise SystemExit("initialize error: %s" % init)
    name = ((init.get("result") or {}).get("serverInfo") or {}).get("name")
    if name != "xq-mcp-test":
        if not name:
            raise SystemExit("missing serverInfo.name: %s" % init)

    send({"jsonrpc": "2.0", "method": "notifications/initialized"})

    send({"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}})
    listed = recv_id(2)
    if "error" in listed:
        raise SystemExit("tools/list error: %s" % listed)
    tools = ((listed.get("result") or {}).get("tools")) or []
    if not any(t.get("name") == "ping" for t in tools):
        raise SystemExit("ping tool missing: %s" % tools)
finally:
    try:
        proc.stdin.close()
    except Exception:
        pass
    try:
        proc.wait(timeout=10)
    except Exception:
        proc.kill()
        proc.wait()

err = proc.stderr.read().splitlines()
print("smoke ok (stderr lines: %s)" % len(err))
PY

#!/usr/bin/env python3
"""Drive Quarkus MCP STDIO native binary; keep stdin open until tools finish."""
from __future__ import annotations

import json
import os
import subprocess
import sys
import time
from typing import Any, Optional


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: spike-stdio.py <binary> [binary-args...]", file=sys.stderr)
        return 2

    binary = sys.argv[1]
    bin_args = sys.argv[2:]
    jdbc_url = os.environ.get("SPIKE_JDBC_URL", "")
    jdbc_user = os.environ.get("SPIKE_JDBC_USER", "spike")
    jdbc_pass = os.environ.get("SPIKE_JDBC_PASS", "spike")
    http_url = os.environ.get("SPIKE_HTTP_URL", "https://example.com")

    stdout_path = "spike-stdout.jsonl"
    stderr_path = "spike-stderr.log"
    open(stdout_path, "w").close()
    stderr_f = open(stderr_path, "w")

    proc = subprocess.Popen(
        [binary, *bin_args],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=stderr_f,
        text=True,
        bufsize=1,
    )
    assert proc.stdin is not None and proc.stdout is not None

    def send(obj: dict[str, Any]) -> None:
        line = json.dumps(obj, separators=(",", ":"))
        proc.stdin.write(line + "\n")
        proc.stdin.flush()

    def recv_id(want: int, timeout: float = 60.0) -> dict[str, Any]:
        deadline = time.time() + timeout
        while time.time() < deadline:
            line = proc.stdout.readline()
            if not line:
                raise RuntimeError(f"EOF waiting for id={want}")
            with open(stdout_path, "a") as out:
                out.write(line)
            try:
                msg = json.loads(line)
            except json.JSONDecodeError:
                continue
            if msg.get("id") == want:
                return msg
        raise TimeoutError(f"timeout waiting for id={want}")

    def assert_ok(msg: dict[str, Any], label: str) -> None:
        if "error" in msg:
            raise AssertionError(f"FAIL {label}: {msg}")
        result = msg.get("result")
        if isinstance(result, dict) and result.get("isError") is True:
            raise AssertionError(f"FAIL {label} (isError): {msg}")
        print(f"PASS {label}", flush=True)

    try:
        send(
            {
                "jsonrpc": "2.0",
                "id": 1,
                "method": "initialize",
                "params": {
                    "protocolVersion": "2024-11-05",
                    "capabilities": {},
                    "clientInfo": {"name": "spike", "version": "0"},
                },
            }
        )
        assert_ok(recv_id(1), "initialize")

        send({"jsonrpc": "2.0", "method": "notifications/initialized"})

        send({"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}})
        assert_ok(recv_id(2), "tools/list")

        send(
            {
                "jsonrpc": "2.0",
                "id": 3,
                "method": "tools/call",
                "params": {"name": "httpGet", "arguments": {"url": http_url}},
            }
        )
        assert_ok(recv_id(3), "httpGet")

        send(
            {
                "jsonrpc": "2.0",
                "id": 4,
                "method": "tools/call",
                "params": {"name": "jwtValid", "arguments": {"mode": "valid"}},
            }
        )
        assert_ok(recv_id(4), "jwtValid")

        send(
            {
                "jsonrpc": "2.0",
                "id": 5,
                "method": "tools/call",
                "params": {"name": "jwtValid", "arguments": {"mode": "expired"}},
            }
        )
        assert_ok(recv_id(5), "jwtValid-expired")

        for idx, kind in enumerate(("alg_none", "tampered", "malformed"), start=6):
            send(
                {
                    "jsonrpc": "2.0",
                    "id": idx,
                    "method": "tools/call",
                    "params": {"name": "jwtInvalid", "arguments": {"kind": kind}},
                }
            )
            assert_ok(recv_id(idx), f"jwtInvalid-{kind}")

        if jdbc_url:
            send(
                {
                    "jsonrpc": "2.0",
                    "id": 9,
                    "method": "tools/call",
                    "params": {
                        "name": "dbSelect1",
                        "arguments": {
                            "jdbcUrl": jdbc_url,
                            "user": jdbc_user,
                            "password": jdbc_pass,
                        },
                    },
                }
            )
            assert_ok(recv_id(9), "dbSelect1")
    finally:
        try:
            proc.stdin.close()
        except Exception:
            pass
        try:
            proc.wait(timeout=10)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait(timeout=5)
        stderr_f.close()

    print("--- stderr (first 40 lines) ---", flush=True)
    with open(stderr_path) as err:
        for i, line in enumerate(err):
            if i >= 40:
                break
            print(line, end="")
    with open(stdout_path) as out:
        print(f"--- stdout line count ---\n{sum(1 for _ in out)}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(str(exc), file=sys.stderr)
        raise SystemExit(1)

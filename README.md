# xq-mcp-test

Java MCP (Model Context Protocol) testing server that ships as a native STDIO binary for Cursor and CI.

The Quality Platform squad owns this project.

## Prerequisites

- Mandrel **25.0.5.1-Final** (JDK 25) with `native-image` on `PATH`
- C toolchain: Xcode Command Line Tools (macOS) or `gcc` + zlib headers (Linux)
- Docker only if you run DB/Testcontainers tests locally

## Build

JVM app:

```bash
./gradlew build
# → build/quarkus-app/quarkus-run.jar
```

Native binary (must disable the jar packaging flag):

```bash
./gradlew build -Dquarkus.native.enabled=true -Dquarkus.package.jar.enabled=false
# → build/xq-mcp-test-0.1.0-SNAPSHOT-runner
```

Skip Docker-backed tests:

```bash
./gradlew test -PskipDbTests
```

## Smoke test (STDIO)

```bash
bash ci/smoke-stdio.sh build/xq-mcp-test-0.1.0-SNAPSHOT-runner
bash ci/smoke-stdio.sh java -jar build/quarkus-app/quarkus-run.jar
```

Expects JSON-RPC only on stdout (logs on stderr) and a `ping` tool.

## Cursor

See `docs/cursor-mcp.json.example`. Point `command` at the absolute path of the runner, reload Cursor, and confirm tool `ping`.

## CI

[![Build](https://github.com/ExperienceQuality/xq-mcp-test/actions/workflows/build.yml/badge.svg)](https://github.com/ExperienceQuality/xq-mcp-test/actions/workflows/build.yml)
[![Test](https://github.com/ExperienceQuality/xq-mcp-test/actions/workflows/test.yml/badge.svg)](https://github.com/ExperienceQuality/xq-mcp-test/actions/workflows/test.yml)

- [Build](https://github.com/ExperienceQuality/xq-mcp-test/actions/workflows/build.yml) — native binary + smoke on `ubuntu-24.04` and `macos-15`
- [Test](https://github.com/ExperienceQuality/xq-mcp-test/actions/workflows/test.yml) — JVM tests + jar smoke (`-PskipDbTests` on macOS)

Native binaries are unsigned; macOS Gatekeeper behaviour is checked in a later story.

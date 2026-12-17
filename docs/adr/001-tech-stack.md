# ADR-001: Tech stack and dependencies

- **Status:** Accepted
- **Date:** Decisions 2026-12-15; versions re-verified 2026-12-15; dual-OS GHA spike closed 2026-12-17 (run 49937995243)
- **Deciders:** David Chau (Quality Platform · Product Owner)
- **Design owner:** Quality Platform · Solution Architect
- **Related:** Epic #1, S1 (#2); pins used by S2 (#3)

## Context

`xq-mcp-test` is a Java MCP testing server that ships as one native binary over STDIO for Cursor (`mcp.json`) and CI. First consumer: `xq-svc-portfolio`. Sibling `jvm-test-kit` uses Java 21, Gradle wrapper 9.6.0, Groovy DSL — this project may differ where native or ownership warrants it.

Research and decisions landed on 2026-12-15 from Maven Central, quarkus.io, docs.quarkiverse.io, GitHub releases, and docs.github.com. Versions were re-checked on 2026-12-15 before writing this ADR.

## Decision drivers

- Native binary on macOS arm64 and Linux x64 first (Windows later).
- STDIO MCP transport; stdout must carry only JSON-RPC (logs on stderr).
- LTS / supported stack preferred over newest non-LTS.
- Build-time tool discovery suited to GraalVM/Mandrel.
- Prefer Quarkus-managed library versions over “latest on Central”.
- Keep seeding simple (plain SQL); schema owned by `xq-db`.
- Defer OpenAPI request validation until David needs it.

## Decision (pins for S2)

| Area | Pin | Notes |
| --- | --- | --- |
| Framework | Quarkus **3.40.2** (LTS) + `io.quarkiverse.mcp:quarkus-mcp-server-stdio` **2.1.1** | LTS community maintenance until 30 Sep 2027. MCP 2.1.1 targets Quarkus 3.40.1.2. |
| Java | **25** LTS (`options.release = 25`, no Gradle `toolchain` block) | Quarkus native guide: “GraalVM for JDK 25 is required”. |
| Native toolchain | **Mandrel 25.0.5.1-Final** | Quarkus-oriented; GraalVM CE 25.6.5.1 is the alternative. |
| Build tool | Gradle **Kotlin DSL**, wrapper **9.7.0**, version catalog | Differs from jvm-test-kit (Groovy) on purpose. |
| CI runners | `ubuntu-24.04` (x64) + `macos-15` (arm64) | Pin Ubuntu away from `ubuntu-latest` (glibc). macOS CI has no Docker; DB/Testcontainers on Linux only. |
| JWT | `quarkus-smallrye-jwt-build` only | Nimbus dropped. Invalid tokens (`alg:none`, tampered, malformed) via plain Base64. |
| Postgres | `quarkus-jdbc-postgresql` + plain SQL script runner | No Flyway. |
| OpenAPI validator | **Deferred** — left for later | No library pinned or spiked in S1. |
| Targets | macOS arm64 + Linux x64 first | Windows, Linux arm64, macOS signing/notarization later. |

**Not chosen now:** Quarkus 4.0.2 + MCP 3.0.0.Alpha1/Beta1 (non-LTS; extension not final). Revisit when MCP 3.0.0 is final or Quarkus 4.1 (planned 27 Jan 2027) lands.

David approved these pins on 2026-12-15. Dual-OS native spike + private-CA check closed 2026-12-17; Status is **Accepted**.

## Options compared

### Java version

| Option | Pros | Cons |
| --- | --- | --- |
| Java 21 LTS | Matches jvm-test-kit; Quarkus 3.40/4 minimum | Quarkus native guide requires GraalVM for JDK 25; native on 21 not documented as supported |
| **Java 25 LTS (chosen)** | Matches native requirement; Mandrel 25.0.5.1 is an LTS build | Differs from jvm-test-kit (irrelevant to binary users) |

### Framework

| Option | Native fit | STDIO | Weight | Verdict |
| --- | --- | --- | --- | --- |
| **Quarkus 3.40.2 + quarkus-mcp-server-stdio 2.1.1** | Build-time `@Tool` discovery; Quarkiverse STDIO native tutorial | Built in | Medium | **Chosen** |
| Quarkus 4.0.2 + MCP 3.0.0.Alpha1/Beta1 | Same shape | Same | Medium | Not now: non-LTS, pre-final extension |
| Official MCP Java SDK 2.2.1 + plain Java + native-image | No native-image statement found in SDK README (**unverified**) | Yes | Lightest | Fallback if Quarkus blocks |
| Spring AI MCP server 2.1.0 | Spring AOT / `McpHints`; native not tried here (**unverified**) | Yes | Heaviest | Not proposed |

### Build tool

| Option | Verdict |
| --- | --- |
| **Gradle Kotlin DSL (wrapper 9.7.0, version catalog)** | **Chosen** — same wrapper as Quarkus 3.40.2; plugin `io.quarkus` |
| Maven | Quarkus primary docs path; fine fallback |

### GraalVM distribution

| Option | Verdict |
| --- | --- |
| **Mandrel 25.0.5.1-Final** | **Chosen** — built for Quarkus; smaller; no unused polyglot |
| GraalVM CE / Oracle GraalVM 25.6.5.1 | Alternative; check Oracle license before Oracle build |

### Libraries

| Need | Chosen | Alternatives | Native status |
| --- | --- | --- | --- |
| HTTP client | `java.net.http.HttpClient` (JDK) | Quarkus REST client; Vert.x WebClient | Linux x64 **pass**; macOS arm64 **pass** (GHA 2026-12-17) |
| JSON | Jackson via `quarkus-jackson` (2.21.8 managed) | JSON-B | Quarkus-supported; DTO records need `@RegisterForReflection` |
| JWT signing | `quarkus-smallrye-jwt-build` (4.6.4 managed) | Nimbus (dropped) | Linux x64 **pass** (valid, expired, invalid Base64); macOS arm64 **pass** |
| OpenAPI validation | Deferred — left for later | swagger-request-validator-core 3.0.0; networknt 3.0.9; openapi4j (unmaintained) | Not spiked |
| Postgres | `quarkus-jdbc-postgresql` (42.7.14 managed) + plain SQL runner | Flyway 12.0.0 (rejected) | Linux x64 **pass**; macOS arm64 DB **N/A** (no Docker on macos-15) |
| Tests | JUnit 6.1.3 via `quarkus-junit5`, AssertJ 3.27.7, Testcontainers 2.0.5, `@QuarkusIntegrationTest` | REST Assured 6.0.1 (managed) | Test-only |

## Verified versions (re-checked 2026-12-15)

Every row includes a source URL and check date.

| Item | Version | Source URL | Checked |
| --- | --- | --- | --- |
| Quarkus LTS line | 3.40 LTS; community until 30 Sep 2027; latest micro **3.40.2.1** (15 Dec 2026); **S2 pins 3.40.2** | https://quarkus.io/releases/ | 2026-12-15 |
| Quarkus non-LTS | 4.0.2; maintenance until 27 Jan 2027; 4.1 planned 27 Jan 2027 | https://quarkus.io/releases/ | 2026-12-15 |
| quarkus-bom (pin) | 3.40.2 | https://repo1.maven.org/maven2/io/quarkus/quarkus-bom/3.40.2/quarkus-bom-3.40.2.pom | 2026-12-15 |
| quarkus-mcp-server-stdio | **2.1.1** stable; Central latest **3.0.0.Beta1** (Quarkus 4) | https://repo1.maven.org/maven2/io/quarkiverse/mcp/quarkus-mcp-server-stdio/maven-metadata.xml | 2026-12-15 |
| Official MCP Java SDK | 2.2.1 | https://repo1.maven.org/maven2/io/modelcontextprotocol/sdk/mcp/maven-metadata.xml | 2026-12-15 |
| Spring AI MCP starter | 2.1.0 | https://repo1.maven.org/maven2/org/springframework/ai/spring-ai-starter-mcp-server/maven-metadata.xml | 2026-12-15 |
| Mandrel | **25.0.5.1-Final** (linux-amd64, linux-aarch64, macos-aarch64, windows-amd64; **no macos-x64**) | https://github.com/graalvm/mandrel/releases/tag/mandrel-25.0.5.1-Final | 2026-12-15 |
| GraalVM CE | 25.6.5.1 | https://www.graalvm.org/release-notes/25.6/ | 2026-12-15 |
| Quarkus native requirement | “GraalVM for JDK 25 is required”; C toolchain needed | https://quarkus.io/guides/building-native-image | 2026-12-15 |
| Gradle current / wrapper pin | current 9.9.4; **wrapper pin 9.7.0** | https://services.gradle.org/versions/current | 2026-12-15 |
| jackson-databind (managed) | 2.21.8 | https://repo1.maven.org/maven2/io/quarkus/quarkus-bom/3.40.2/quarkus-bom-3.40.2.pom | 2026-12-15 |
| smallrye-jwt-build (managed) | 4.6.4 | https://repo1.maven.org/maven2/io/quarkus/quarkus-bom/3.40.2/quarkus-bom-3.40.2.pom | 2026-12-15 |
| nimbus-jose-jwt (managed, unused) | 10.9.1 managed; Central latest 10.11.1 | https://repo1.maven.org/maven2/io/quarkus/quarkus-bom/3.40.2/quarkus-bom-3.40.2.pom and https://repo1.maven.org/maven2/com/nimbusds/nimbus-jose-jwt/maven-metadata.xml | 2026-12-15 |
| postgresql JDBC (managed) | 42.7.14 managed; Central latest 42.7.15 | https://repo1.maven.org/maven2/io/quarkus/quarkus-bom/3.40.2/quarkus-bom-3.40.2.pom and https://repo1.maven.org/maven2/org/postgresql/postgresql/maven-metadata.xml | 2026-12-15 |
| testcontainers (managed) | 2.0.5 (`org.testcontainers:testcontainers-postgresql`) | https://repo1.maven.org/maven2/io/quarkus/quarkus-bom/3.40.2/quarkus-bom-3.40.2.pom and https://repo1.maven.org/maven2/org/testcontainers/testcontainers-postgresql/maven-metadata.xml | 2026-12-15 |
| AssertJ | **3.27.7** (Central latest 4.0.0-M1 milestone — not used) | https://repo1.maven.org/maven2/org/assertj/assertj-core/maven-metadata.xml | 2026-12-15 |
| swagger-request-validator-core | 3.0.0 (deferred) | https://repo1.maven.org/maven2/com/atlassian/oai/swagger-request-validator-core/maven-metadata.xml | 2026-12-15 |
| networknt json-schema-validator | 3.0.9 (deferred) | https://repo1.maven.org/maven2/com/networknt/json-schema-validator/maven-metadata.xml | 2026-12-15 |
| GitHub runners | `macos-15` arm64; `ubuntu-24.04` x64 | https://docs.github.com/en/actions/reference/runners/github-hosted-runners | 2026-12-15 |
| graalvm/setup-graalvm | `@v1` / `v1.6.11`; Mandrel + aarch64 | https://github.com/graalvm/setup-graalvm | 2026-12-15 |
| Native jar-disable flag | `-Dquarkus.package.jar.enabled=false` required | https://github.com/quarkusio/quarkus/issues/43661 | 2026-12-15 |

## Spike results

Throwaway project on branch `spike/s1-native` (do not merge): Quarkus 3.40.2 + mcp-stdio 2.1.1 + Mandrel 25.0.5.1-Final. Evidence: GitHub Actions run https://github.com/ExperienceQuality/xq-mcp-test/actions/runs/49937995243 (2026-12-17). OpenAPI validator: **deferred — left for later** (not spiked).

### Linux x64 — PASS

| Check | Result |
| --- | --- |
| Native build | PASS (SA 2026-12-15: ~85 s, peak RSS ~3.95 GB, ~65 MB; GHA ubuntu-24.04 2026-12-17 also PASS) |
| MCP initialize / tools/list over STDIO | PASS |
| stdout = JSON-RPC only; logs on stderr | PASS |
| JDK `HttpClient` HTTPS (public CA) | PASS (SA) |
| HTTPS against a **private CA** via runtime `-Djavax.net.ssl.trustStore` (PKCS12) | **PASS** (GHA 2026-12-17: `httpGet` → `https://localhost:8443/` with trustStore) |
| JWT valid + expired (`smallrye-jwt-build`) | PASS |
| Invalid JWT (`alg:none`, tampered, malformed) via Base64 | PASS (build tools return tokens; SA noted verifier SRJWT07000 coarseness) |
| JDBC `select 1` via `quarkus-jdbc-postgresql` + Postgres 18 | PASS |
| Record/DTO return + `@RegisterForReflection` | PASS |
| Uncaught tool failures | opaque JSON-RPC `-32603`; keep stdin open until tools finish (EOF shuts CDI) |
| JWT keys as resources | Need `quarkus.native.resources.includes` |
| CI note | `graalvm/setup-graalvm@v1.6.11` works on Linux for Mandrel |

### macOS arm64 — PASS (GHA `macos-15`, 2026-12-17)

| Check | Result |
| --- | --- |
| Native build | PASS — `Mach-O 64-bit executable arm64`, ~52 MB runner |
| Mandrel install | PASS via **manual** `mandrel-java25-macos-aarch64-25.0.5.1-Final` tarball (`setup-graalvm@v1.6.11` still requests a non-existent `darwin-aarch64` asset) |
| MCP initialize / tools/list / httpGet / JWT valid+invalid | PASS |
| JDBC | **N/A** — no Docker on macos-15; DB coverage is Linux-only |
| Local Intel Mac | Cannot build Mandrel macOS (no macos-x64 asset); Docker native OOM at ~3.82 GiB |

## Consequences

- S2 may start from these pins; no OpenAPI, Flyway, or Nimbus dependencies.
- CI must use Mandrel 25 and Java 25; macOS job skips Docker/DB tests (`-PskipDbTests`).
- Core DTOs and tool results need reflection registration for native.
- Invalid JWT diagnosis will be coarse (shared SRJWT07000) unless tool stories add content-based checks.
- Quarkus 4 / MCP 3 migration is a deliberate revisit, not a quiet bump.

## Revisit triggers

- Quarkus 4.1 release (planned 27 Jan 2027) or `quarkus-mcp-server` 3.0.0 final.
- David requests OpenAPI contract validation (then spike swagger-request-validator-core / networknt for native).
- S2 CI native smoke fails on `macos-15` or `ubuntu-24.04`.
- JWT key strategy decision (runtime vs baked-in) when the JWT tool story starts.
- Need for Linux arm64 or Windows binaries.

## Solution Architect review

- Reviewer: Quality Platform · Solution Architect
- Date: 2026-12-15
- Changes incorporated: Mandrel over Oracle GraalVM; Gradle 9.7.0; `ubuntu-24.04` pin; no Flyway; no Nimbus; OpenAPI deferred; native jar-disable flag; JWT resource includes; `quarkus-jdbc-postgresql` for native registration.

## Approval

David approved the stack pins on 2026-12-15: Quarkus 3.40.2 LTS, Java 25, Mandrel 25.0.5.1-Final, Gradle 9.7.0 Kotlin DSL, plain SQL seeding, no Nimbus, CI on `ubuntu-24.04` + `macos-15`, OpenAPI validation deferred.

Goldfish review (2026-12-16): **request changes** — dual-platform spike, private-CA confirm, and version source URLs. URLs fixed; dual-OS + private-CA closed in GHA run 49937995243 (2026-12-17). Status **Accepted**. Re-goldfish required before S1 delivery close.

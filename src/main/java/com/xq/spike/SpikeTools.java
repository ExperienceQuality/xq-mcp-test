package com.xq.spike;

import io.quarkiverse.mcp.server.Tool;
import jakarta.enterprise.context.ApplicationScoped;
import io.quarkiverse.mcp.server.ToolCallException;
import io.quarkus.runtime.annotations.RegisterForReflection;
import io.smallrye.jwt.build.Jwt;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.sql.DriverManager;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;

@ApplicationScoped
public class SpikeTools {

    @RegisterForReflection
    public record HttpResult(int status, String bodyPrefix) {}

    @RegisterForReflection
    public record JwtResult(String kind, boolean parsedOrBuilt, String detail) {}

    @RegisterForReflection
    public record DbResult(boolean ok, String detail) {}

    @Tool(structuredContent = true, description = "GET a public URL via JDK HttpClient")
    public HttpResult httpGet(String url) {
        try {
            HttpClient client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build();
            HttpRequest req = HttpRequest.newBuilder(URI.create(url)).GET().timeout(Duration.ofSeconds(15)).build();
            HttpResponse<String> res = client.send(req, HttpResponse.BodyHandlers.ofString());
            String body = res.body() == null ? "" : res.body();
            return new HttpResult(res.statusCode(), body.substring(0, Math.min(80, body.length())));
        } catch (Exception e) {
            throw new ToolCallException("http failed: " + e.getMessage(), e);
        }
    }

    @Tool(structuredContent = true, description = "Build a valid or expired JWT via smallrye-jwt-build")
    public JwtResult jwtValid(String mode) {
        try {
            if ("expired".equals(mode)) {
                String token = Jwt.claims().subject("spike").expiresAt(Instant.now().minusSeconds(60)).sign();
                return new JwtResult("expired", true, token.substring(0, Math.min(40, token.length())));
            }
            String token = Jwt.claims().subject("spike").expiresAt(Instant.now().plusSeconds(300)).sign();
            return new JwtResult("valid", true, token.substring(0, Math.min(40, token.length())));
        } catch (Exception e) {
            throw new ToolCallException("jwt build failed: " + e.getMessage(), e);
        }
    }

    @Tool(structuredContent = true, description = "Build invalid JWT shapes with plain Base64")
    public JwtResult jwtInvalid(String kind) {
        Base64.Encoder enc = Base64.getUrlEncoder().withoutPadding();
        String headerNone = enc.encodeToString("{\"alg\":\"none\",\"typ\":\"JWT\"}".getBytes(StandardCharsets.UTF_8));
        String payload = enc.encodeToString("{\"sub\":\"spike\"}".getBytes(StandardCharsets.UTF_8));
        return switch (kind) {
            case "alg_none" -> new JwtResult("alg_none", true, headerNone + "." + payload + ".");
            case "malformed" -> new JwtResult("malformed", true, "not-a-jwt");
            case "tampered" -> {
                String token = Jwt.claims().subject("spike").expiresAt(Instant.now().plusSeconds(300)).sign();
                String[] parts = token.split("\\.");
                String badPayload = enc.encodeToString("{\"sub\":\"hacker\"}".getBytes(StandardCharsets.UTF_8));
                yield new JwtResult("tampered", true, parts[0] + "." + badPayload + "." + parts[2]);
            }
            default -> throw new ToolCallException("unknown kind: " + kind);
        };
    }

    @Tool(structuredContent = true, description = "select 1 against JDBC URL (postgres)")
    public DbResult dbSelect1(String jdbcUrl, String user, String password) {
        try (var conn = DriverManager.getConnection(jdbcUrl, user, password);
             var st = conn.createStatement();
             var rs = st.executeQuery("select 1")) {
            rs.next();
            return new DbResult(rs.getInt(1) == 1, "select 1 ok");
        } catch (Exception e) {
            throw new ToolCallException("db failed: " + e.getMessage(), e);
        }
    }
}

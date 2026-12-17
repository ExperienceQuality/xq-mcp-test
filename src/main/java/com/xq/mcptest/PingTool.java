package com.xq.mcptest;

import io.quarkiverse.mcp.server.Tool;
import jakarta.enterprise.context.ApplicationScoped;

@ApplicationScoped
public class PingTool {
    @Tool(name = "ping", description = "Returns pong. Used to smoke-test the server.")
    public String ping() {
        return "pong";
    }
}

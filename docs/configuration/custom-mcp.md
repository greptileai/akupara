# Custom MCP for review context (beta)

An organization administrator can connect a Streamable HTTP MCP server so Greptile can look up context during a code review. This works with Bubblewrap and requires outbound access from Web and the review runtime. The [inbound Greptile API and MCP ingress](networking.md#optional-rest-api-and-mcp-ingress) is independent.

## Enable review tools

Merge these settings into your Helm values and upgrade the release. Both deployment templates already set `CUSTOM_MCP_ENABLED=true`. These settings enable integration tools beyond Custom MCP, so check which providers are connected first. An explicit organization-level setting takes precedence over the deployment defaults.

```yaml
components:
  web:
    extraEnv:
      CUSTOM_MCP_AUTH_METHOD: "oauth"
      INTEGRATION_INTENT_CONTEXT_ENABLED: "true"
  worker:
    extraEnv:
      INTEGRATION_INTENT_CONTEXT_ENABLED: "true"
      INTEGRATION_REVIEW_TOOLS_ENABLED: "true"
      INTEGRATION_REVIEW_TOOLS_VIA_VAULT_ENABLED: "true"
```

For Docker Compose, set the same four distinct environment variables in `deploy/docker-compose/.env` and recreate Web and Worker. The worker requires both review-tool switches. Custom MCP connects directly to the server and passes its credential to the review runtime. Use a dedicated, least-privilege credential and restrict network access accordingly.

## Connect and verify

1. Choose one connection method for Web. Use `oauth` for a private server. Use a server with dynamic client registration or supply its pre-registered public client ID in Web’s `CUSTOM_MCP_OAUTH_CLIENT_ID`. Allow the callback `https://<web-host>/api/custom-mcp` and ensure Web can reach the OAuth endpoints. The default `apikey` method requires an HTTPS host that resolves to public IP addresses.
2. As an organization administrator, open **Settings → Integrations → Custom MCP**. Connect the server and restrict access to a read-only lookup tool. For API keys, leaving **Allowed tools** blank permits all tools. For OAuth, restrict the account’s permissions on the MCP server.
3. Put a unique, harmless test value behind that tool. Open a test PR that asks Greptile to look up the value by its key. Confirm the MCP server received a successful `tools/call` for that tool and the review used the expected value. A successful connection only proves tool discovery.
4. To stop sharing context, disconnect the server in Settings. Remove the opt-in environment overrides and redeploy if you no longer need integration tools.

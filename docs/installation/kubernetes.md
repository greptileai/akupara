# Install with Kubernetes

Helm 3 deployment for a Kubernetes cluster. Confirm [requirements](./requirements.md) first.

All commands below run from `deploy/kubernetes/` unless noted.

## Layout

- `charts/greptile` — Greptile application chart
- `charts/profiles` — values profiles, including `values.user.example.yaml`
- `scripts/` — validation and bootstrap helpers

The chart deploys Greptile workloads only: `web`, `auth-v2` and `hydra` (legacy `auth` when `authV2.enabled: false`), `api`, `chunker`, `worker`, `webhook`, `jobs`, `llmproxy`, `redis`, optional Jackson for SAML, and an optional bundled Postgres. Hatchet is installed separately.

## 1. Install an ingress controller

Greptile creates Ingress resources but does not install a controller. Install `ingress-nginx` once per cluster:

```bash
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update
helm upgrade --install nginx-ingress ingress-nginx/ingress-nginx \
  -n ingress-nginx \
  --create-namespace
```

Verify:

```bash
kubectl get pods -n ingress-nginx
kubectl get svc -n ingress-nginx
kubectl get ingressclass
```

Expected:

- An ingress class named `nginx`
- A controller service (`nginx-ingress-ingress-nginx-controller`) with endpoints

Then set:

```yaml
ingress:
  className: nginx
```

## 2. Install Hatchet

```bash
helm repo add hatchet https://hatchet-dev.github.io/hatchet-charts
helm upgrade --install hatchet-stack hatchet/hatchet-stack \
  -f ./charts/profiles/hatchet-values.yaml
```

Verify Hatchet is healthy before continuing:

```bash
kubectl get pods
kubectl get svc hatchet-stack-api hatchet-stack-engine
```

## 3. Bootstrap values

```bash
./scripts/validate.sh
./scripts/init-values.sh
```

`init-values.sh`:

- Creates `./charts/profiles/values.user.yaml` from the example if needed
- Generates `JWT_SECRET`
- Generates `TOKEN_ENCRYPTION_KEY`
- Generates `LITELLM_MASTER_KEY`
- Generates `WEB_TRIGGER_SECRET`
- Generates `WEBHOOK_SECRET`
- Generates `GF_SECURITY_ADMIN_PASSWORD` (Grafana admin login, used only when `o11y.enabled`)
- Attempts to generate `HATCHET_CLIENT_TOKEN` from the running Hatchet release

Hatchet must already be deployed and reachable for automatic `HATCHET_CLIENT_TOKEN` generation to succeed.

## 4. Configure values

Edit `./charts/profiles/values.user.yaml` and set:

- `global.registry`, `global.tag`
- `network.appUrl`, `network.webhookUrl`, `network.apiUrl`, and `network.authUrl` (the https OIDC issuer) — see [Networking](../configuration/networking.md)
- GitHub and model API keys — see [GitHub App creation](../configuration/github_app_creation.md) and [LLM providers](../configuration/llm-providers.md)
- Or switch to `secrets.mode=external`

### Feature flags

Set static boolean flags under `features.feature_flags`. The chart serializes the map into `FEATURE_FLAGS_JSON` in the shared ConfigMap, which every Greptile component receives.

```yaml
features:
  feature_flags:
    new-review-flow: true
    beta-summary: false
```

### Secrets modes

**Native (default):** `secrets.mode=native` with keys in `secrets.native.*`. Prefer `./scripts/init-values.sh` for fresh installs.

**External Secrets Operator:** set `secrets.mode=external` and configure `secrets.external.secretStoreRef` and `secrets.external.data`. The chart renders an `ExternalSecret` targeting the same secret name consumed by all workloads.

In native mode the chart generates the keys below; in external mode your store must supply them. The keys marked required are pulled by an explicit `secretKeyRef`, so a missing one leaves the pod in `CreateContainerConfigError` (feature-gated keys only when that feature is on):

Always required (llmproxy):
- `LITELLM_MASTER_KEY`, `LLM_PROXY_KEY`
- `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `AZURE_OPENAI_API_KEY`
- `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`

Required when `saml.enabled` and `components.jackson.enabled`:
- `DATABASE_URL`, `DB_URL`, `WEBHOOK_SECRET`, `JWT_SECRET`
- `JACKSON_DB_ENCRYPTION_KEY`, `AUTH_BOXYHQ_API_KEY`, `AUTH_BOXYHQ_SAML_ID`, `AUTH_BOXYHQ_SAML_SECRET`
- `JACKSON_ADMIN_CREDENTIALS`, `JACKSON_PUBLIC_KEY`, `JACKSON_PRIVATE_KEY`

Required when `pgbouncer.enabled` (the default):
- `DB_PASSWORD`

Required when `authV2.enabled` (the default):
- `DIRECT_URL` (hydra's DSN), `CSRF_SECRET`, `HYDRA_SYSTEM_SECRET`, `HYDRA_TOKEN_HOOK_SECRET`
- `HYDRA_WEB_CLIENT_SECRET` — must stay stable across upgrades; rotating it desyncs the seeded web OAuth client

Required when `o11y.enabled`:
- `GF_SECURITY_ADMIN_PASSWORD`

Required when `redis.external.host` is empty (the default):
- `REDIS_PASSWORD`

The remaining app secrets are consumed via `envFrom` (whole-secret) and so are not required at container start, but the app needs them: `DATABASE_URL`, `VECTOR_DB_URL`, `JWT_SECRET`, `TOKEN_ENCRYPTION_KEY`, `WEB_TRIGGER_SECRET`, `WEBHOOK_SECRET`, `HATCHET_CLIENT_TOKEN`, the `GITHUB_*` / `AUTH_GITHUB_*` keys, and `SMTP_PASSWORD`.

To give one component secrets of its own, set `components.<name>.secrets`. The chart writes them to a Secret named `<release>-<name>-secrets` that only that component loads. To pass a shared Secret key to a component, list it in `components.<name>.secretEnv`. To pass it under a different variable name, map the variable to the key in `components.<name>.secretEnvMap`. Jackson reads `AUTH_BOXYHQ_SAML_SECRET` as `CLIENT_SECRET_VERIFIER` this way. Rendering fails if a key in `components.<name>.secrets` is also in that component's `secretEnv` or `secretEnvMap`.
In native mode, `secrets.extra` adds your own keys to the shared Secret. Rendering fails if one of them is a key the chart already sets. `helm uninstall` leaves this Secret in place.

On `helm upgrade`, a pod restarts when an env or secret value it gets from your Helm values changes. The llmproxy pod also restarts when you edit `files/llmproxy-config.yaml`. Pods don't restart for ConfigMaps and Secrets the chart doesn't render: those in `envFromConfigMap` and `envFromSecret`, and the values in your external secret store. Restart the pods yourself after changing them.

### Worker sandboxing

The `worker` deployment runs privileged with `SYS_ADMIN` and a `/sys/fs/cgroup` mount so review sandboxing can work. Clusters with restrictive pod security policies must allow this.

For releases that support Kubernetes sandboxes, set `components.worker.extraEnv.REVIEW_BACKEND` to `kubernetes` after configuring the sandbox orchestrator, T-Rex template, and workflow. The chart passes the same backend to `web` so the review page can offer T-Rex across the instance. This setting does not provision sandboxes or turn on automatic T-Rex runs.

### Bundled database defaults

The chart includes PgBouncer with transaction pooling and basic timeout protections, plus a Postgres `idle_in_transaction_session_timeout` of `5min`. These are sensible defaults for fresh installs; they do not replace backups, monitoring, or capacity planning.

To use managed Postgres instead of the bundled chart, disable `postgres` and set `externalDatabase.*` in values.

### Redis

The chart runs Valkey, a Redis-compatible server, on `redis.port` (default `6379`). Add server flags with `redis.extraArgs`, for example `["--maxmemory", "1gb"]`. Valkey requires a password. In native mode, leave `secrets.native.REDIS_PASSWORD` empty and the chart generates one on install and keeps it across upgrades.

To use an existing Redis instead of the bundled one, set `redis.external.host` and `redis.port`, plus `redis.external.tls` if it needs TLS. If it requires a password, set `secrets.native.REDIS_PASSWORD` in native mode. With `secrets.mode: external`, map `REDIS_PASSWORD` through `secrets.external.data` instead.

### Observability (optional)

Most deployments already run an observability platform. Point Greptile at its OTLP/HTTP collector by setting `OTEL_EXPORTER_OTLP_ENDPOINT` under `env.shared`. Set `o11y.enabled=true` instead to run a bundled Grafana LGTM stack, which pins every component's endpoint to itself. See [Observability](../operations/observability.md).

## 5. Deploy Greptile

```bash
helm dependency update ./charts/greptile
helm upgrade --install greptile ./charts/greptile \
  -f ./charts/profiles/values.user.yaml
```

## 6. Verify rollout

```bash
kubectl get pods -l app.kubernetes.io/instance=greptile
kubectl get svc
kubectl get ingress
kubectl logs deploy/greptile-web
```

Minimum healthy set for a bundled-database install:

- `greptile-postgres`
- `greptile-pgbouncer`
- `greptile-redis`
- `greptile-api`
- `greptile-auth-v2`
- `greptile-hydra`
- `greptile-web`
- `greptile-webhook`
- `greptile-worker`
- `greptile-chunker`
- `greptile-jobs`
- `greptile-llmproxy`

With auth v2 (the default), `greptile-auth` is replaced by `greptile-auth-v2` and `greptile-hydra`.

Confirm Hatchet UI shows registered workers (`chunker`, `worker`).

## Next steps

- Configure and expose the right services: [Networking](../configuration/networking.md)
- If using GitHub, you need to create a GitHub App in your GitHub instance: [GitHub App creation](../configuration/github_app_creation.md)
- (Optional) Set up SSO for your organization: [SSO](../configuration/sso.md)

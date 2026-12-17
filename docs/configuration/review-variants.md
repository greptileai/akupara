# Self-hosted review variant selection

A Greptile review depends on two things:

1. **The LLM provider and the model.** For example, OpenAI with GPT or Anthropic with Claude Sonnet/Opus. (Provided by you)
2. **The prompt instructions and its structure.** We call this the **variant**. (Provided by Greptile)

We compare models and variants against each other with an internal eval system. For self-hosted deployments, the Anthropic policy is `rsv11`. The default OpenAI policy is `review-v5.4-no-diagrams@1`. The previous policies `greptile-v5.3@6` and `v5.2-tiers@2` remain available. Use `v5.2-tiers@2` when the deployment does not have access to `gpt-6.1-sol` yet.

| Recommendation | Use when | Seeded routing policy |
| --- | --- | --- |
| OpenAI (default) | Access to `gpt-6.1-sol` and `gpt-6-luna` | `review-v5.4-no-diagrams@1` |
| Anthropic | Claude Sonnet 4.6 | `native-rsv11-stndrd4-expansion@3` |
| OpenAI | The deployment has access to `gpt-6.1-sol` | `greptile-v5.3@6` |
| OpenAI | The deployment does not have access to `gpt-6.1-sol` yet | `v5.2-tiers@2` |

These policies are seeded when the migration job runs. Pick one by setting the worker fleet default below. A namespace `routing.review` binding overrides this default for that namespace. The LiteLLM sections list the models each policy requires.

## Worker environment

Set these on the worker.

**Docker Compose** — set in `deploy/docker-compose/.env`:

```bash
REVIEW_WORKFLOW_ROUTING_ENABLED=true
DEFAULT_NATIVE_ROUTING_POLICY=review-v5.4-no-diagrams@1
FEATURE_FLAGS_JSON='{"effort-levels":true,"pr-detail-page":true,"pr-chat-enabled":true}'
```

`FEATURE_FLAGS_JSON` is shared by every Greptile container. With `effort-levels` set to `true`, Base, Plus, and Apex are available. Set `effort-levels` to `false` to disable Plus and Apex for the whole instance. Every review then runs at Base, which limits inference cost. Set `pr-detail-page` and `pr-chat-enabled` to `true` to enable the review UI and pull request chat.

Set `DEFAULT_NATIVE_ROUTING_POLICY` to `v5.2-tiers@2` when the deployment does not have access to `gpt-6.1-sol` yet. Docker Compose and the Helm chart ship `review-v5.4-no-diagrams@1`. This policy requires `gpt-6.1-sol` and `gpt-6-luna` through the LLM proxy.

Recreate the worker so it loads the environment. From `deploy/docker-compose`, run `./bin/restart-greptile.sh`, or `docker compose up -d --force-recreate greptile-worker`.

**Kubernetes** — set `appConfig` in chart values. The worker maps these onto `REVIEW_WORKFLOW_ROUTING_ENABLED` and `DEFAULT_NATIVE_ROUTING_POLICY`:

```yaml
appConfig:
  reviewWorkflowRoutingEnabled: "true"
  defaultNativeRoutingPolicy: "review-v5.4-no-diagrams@1"
features:
  feature_flags:
    effort-levels: true
    auto-effort-routing: true
    pr-detail-page: true
    pr-chat-enabled: true
```

| Policy | `DEFAULT_NATIVE_ROUTING_POLICY` |
| --- | --- |
| review-v5.4-no-diagrams (default) | `review-v5.4-no-diagrams@1` |
| rsv11 | `native-rsv11-stndrd4-expansion@3` |
| greptile-v5.3 | `greptile-v5.3@6` |
| v5.2 tiers | `v5.2-tiers@2` |

## LiteLLM: rsv11

`rsv11` is the Anthropic-based variant. It requires Claude Sonnet 4.6 and the following model alias to be set in litellm config.yaml:

| `model_name` the worker sends | Hosted alias | Upstream |
| --- | --- | --- |
| `review` | `review` → `claude-sonnet-4-6` | `claude-*` → `anthropic/claude-*`. |

`review` must be a `model_name` or `model_group_alias`. A model named `sonnet` does not receive this traffic. Point it at a Sonnet the deployment can call. This is required for every review.

`post-review-gate` is used only on a later review that already has Greptile comments. It is optional but highly recommended: a missing route fails open and the review still posts.

| `model_name` | Hosted alias | Upstream |
| --- | --- | --- |
| `post-review-gate` | `post-review-gate` → `gpt-6-luna-sampling` | `openai/gpt-6-luna` via Responses. For the Claude API, set the alias to `claude-haiku-5-5`. |

```yaml
model_group_alias:
  review: claude-sonnet-4-6
  # optional, later reviews only
  post-review-gate: gpt-6-luna-sampling
```

`claude-sonnet-4-6` still needs a `model_list` route, such as the `claude-*` wildcard or a Bedrock model id. The bundled `gpt-6-luna-sampling` entry defaults to `reasoning_effort: none` so the gate can send temperature.

## LiteLLM: OpenAI policies

`review-v5.4-no-diagrams@1` requires `gpt-6.1-sol` and `gpt-6-luna`. Kubernetes uses a dedicated `gpt-6-luna` route for Luna and the `gpt-6*` wildcard for `gpt-6.1-sol`. Docker Compose uses the wildcard for both models. Preserve these routes when customizing the proxy.

`greptile-v5.3@6` and `v5.2-tiers@2` call OpenAI. They do not call `review` or `post-review-gate`.

`greptile-v5.3@6` requires `gpt-6.1-sol`, `gpt-6-sol`, `gpt-6-luna`, and `dsv4-flash-leased-nothink`.

`v5.2-tiers@2` requires `gpt-6-sol`, `gpt-5.6-luna`, and `dsv4-flash-leased-nothink`.

`dsv4-flash-leased-nothink` is an alias. These configs forward it to `gpt-5.6-luna` with `reasoning_effort: low`. The `gpt-6*` wildcard also covers `gpt-6-sol`. The GPT-6 routes, the explicit `gpt-5.6-luna` route, and the alias use Responses API mode. [`deploy/docker-compose/llmproxy-config.yaml`](../../deploy/docker-compose/llmproxy-config.yaml) and [`deploy/kubernetes/charts/greptile/files/llmproxy-config.yaml`](../../deploy/kubernetes/charts/greptile/files/llmproxy-config.yaml) show how the models and alias have to be configured in the LiteLLM config.

### Auto Mode on Kubernetes

For PR reviews using **Auto**, the chart enables Luna to choose the review tier based on the change. The dedicated `gpt-6-luna` route drops the request's `service_tier` field so LiteLLM can use the endpoint's default tier. If your endpoint supports OpenAI Priority, remove `service_tier` from that route's `additional_drop_params` to shorten the wait before review by a few seconds. If classification fails, the worker falls back to choosing a tier by changed-file count.

To verify a deployment, see [Verify OpenAI review tiers](../operations/verify-v52-review-tiers.md).

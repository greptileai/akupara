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

## Auto Mode

With effort levels enabled, Auto uses `gpt-6-luna` to choose Base, Plus or Apex. If the classifier is unavailable, Auto falls back to file count. The `auto-base-plus-routing` flag adds a choice to limit Auto to Base and Plus. Enabling the flag leaves the existing tier selection unchanged until an administrator selects the cap in Code Review settings.

Both bundled proxies drop `service_tier` on the exact `gpt-6-luna` route by default. If your endpoint supports Priority, remove `service_tier` from that route’s `additional_drop_params` to request Priority, which can save a few seconds on eligible reviews.

## Worker environment

Set the routing policy on the worker and share the feature flags with Web, API and Worker. Headless API and CLI reviews require both `REVIEW_WORKFLOW_ROUTING_ENABLED` and `HEADLESS_REVIEW_ROUTING_ENABLED` for Plus and Apex.

**Docker Compose** — set in `deploy/docker-compose/.env`:

```bash
REVIEW_WORKFLOW_ROUTING_ENABLED=true
HEADLESS_REVIEW_ROUTING_ENABLED=true
DEFAULT_NATIVE_ROUTING_POLICY=review-v5.4-no-diagrams@1
FEATURE_FLAGS_JSON='{"effort-levels":true,"auto-base-plus-routing":true,"pr-detail-page":true,"pr-chat-enabled":true}'
```

`FEATURE_FLAGS_JSON` is shared by every Greptile container. With `effort-levels` set to `true`, Base, Plus, and Apex are available. Set `effort-levels` to `false` to disable Plus and Apex for the whole instance. Every review then runs at Base, which limits inference cost. Set `pr-detail-page` and `pr-chat-enabled` to `true` to enable the review UI and pull request chat.

Set `DEFAULT_NATIVE_ROUTING_POLICY` to `v5.2-tiers@2` when the deployment does not have access to `gpt-6.1-sol` yet. Docker Compose and the Helm chart ship `review-v5.4-no-diagrams@1`. This policy requires `gpt-6.1-sol` and `gpt-6-luna` through the LLM proxy.

After changing shared flags or proxy routes, recreate the affected services. From `deploy/docker-compose`, run `./bin/restart-greptile.sh --force`.

**Kubernetes** — set `appConfig` in chart values. The chart sets both worker routing switches from `reviewWorkflowRoutingEnabled` and the policy from `defaultNativeRoutingPolicy`.

```yaml
appConfig:
  reviewWorkflowRoutingEnabled: "true"
  defaultNativeRoutingPolicy: "review-v5.4-no-diagrams@1"
features:
  feature_flags:
    effort-levels: true
    auto-base-plus-routing: true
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

`review-v5.4-no-diagrams@1` requires `gpt-6.1-sol` and `gpt-6-luna`. Keep the bundled `gpt-6*` wildcard and the exact `gpt-6-luna` route when customizing the proxy configuration.

`greptile-v5.3@6` and `v5.2-tiers@2` call OpenAI. They do not call `review` or `post-review-gate`.

`greptile-v5.3@6` requires `gpt-6.1-sol`, `gpt-6-sol`, `gpt-6-luna`, and `dsv4-flash-leased-nothink`.

`v5.2-tiers@2` requires `gpt-6-sol`, `gpt-5.6-luna`, and `dsv4-flash-leased-nothink`.

`dsv4-flash-leased-nothink` is an alias. These configs forward it to `gpt-5.6-luna` with `reasoning_effort: low`. The `gpt-6*` wildcard handles `gpt-6-sol` and `gpt-6.1-sol`. The exact `gpt-6-luna` route takes precedence over the wildcard. Both Luna routes, the wildcard and the alias use Responses API mode. [`deploy/docker-compose/llmproxy-config.yaml`](../../deploy/docker-compose/llmproxy-config.yaml) and [`deploy/kubernetes/charts/greptile/files/llmproxy-config.yaml`](../../deploy/kubernetes/charts/greptile/files/llmproxy-config.yaml) show how the models and alias have to be configured in the LiteLLM config.

To verify Auto Mode, select **Auto** in Code Review settings and confirm **Auto can pick** offers the Base and Plus limit. Run a review on a new test PR and check the proxy logs for a successful `gpt-6-luna` request before the review starts.

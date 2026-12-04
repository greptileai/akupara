# LLM providers

Greptile sends model traffic through an internal LiteLLM proxy (`greptile-llmproxy`). Configure provider credentials and, if needed, model aliases. If you already maintain your own LiteLLM proxy, you can skip deploying Greptile's proxy and reuse your instance. In that case, define the same model aliases as in Greptile's LiteLLM [config.yaml](../../deploy/docker-compose/llmproxy-config.yaml) and point `LLM_PROXY_BASE_URL` at your proxy.

## Supported providers

- Anthropic (required unless you use Bedrock for the same models)
- OpenAI
- Azure AI Foundry
- AWS Bedrock

Recommended rate limits: at least 100 requests per minute and 800,000 tokens per minute.

## Docker Compose

Set keys and base URLs in `deploy/docker-compose/.env`. Leave unused providers untouched.

```bash
# Anthropic
ANTHROPIC_BASE_URL='https://api.anthropic.com'
ANTHROPIC_API_KEY='sk-ant-secret_key'

# OpenAI
OPENAI_BASE_URL='https://api.openai.com/v1/'
OPENAI_API_KEY='sk-openai_key'

# Azure OpenAI
AZURE_OPENAI_BASE_URL='https://onboardai.openai.azure.com/'
AZURE_OPENAI_API_KEY='azure_key'
AZURE_OPENAI_API_VERSION='2024-07-18'

# AWS Bedrock
AWS_ACCESS_KEY_ID='aws_access_key'
AWS_SECRET_ACCESS_KEY='aws_secret_key'
AWS_REGION_NAME='us-east-1'
```

For Bedrock, create a long-term access key under **AWS Bedrock > API Keys > Long-term API Keys** first.

Model routing lives in `deploy/docker-compose/llmproxy-config.yaml`. Bedrock and Azure examples are commented in that file; uncomment and adjust `model_list` entries to match the models you have access to.

## Kubernetes

Put API keys in `secrets.native.*` (or your external secret store):

- `ANTHROPIC_API_KEY` (required for default Anthropic routing)
- `OPENAI_API_KEY`
- `AZURE_OPENAI_API_KEY`
- `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`

LiteLLM config is `charts/greptile/files/llmproxy-config.yaml`. Chart values also expose `llm.anthropicBaseUrl`, `llm.openaiBaseUrl`, and `llm.azureOpenaiUrl`.

## GPT-based review routing

Docker Compose and the Helm chart default to the rsv11 policy: `REVIEW_WORKFLOW_ROUTING_ENABLED=true` and `DEFAULT_NATIVE_ROUTING_POLICY=native-rsv11-stndrd4-expansion@3`. See `docs/configuration/review-variants.md` for the supported policies.

If you use GPT for reviews, set the GPT routing policy instead.

**Docker Compose** — in `.env`:

```bash
REVIEW_WORKFLOW_ROUTING_ENABLED=true
DEFAULT_NATIVE_ROUTING_POLICY=native-rod-gpt-simp-v6-composed-primary@1
```

**Kubernetes** — override `appConfig` in chart values. The worker already maps these onto `REVIEW_WORKFLOW_ROUTING_ENABLED` and `DEFAULT_NATIVE_ROUTING_POLICY`:

```yaml
appConfig:
  reviewWorkflowRoutingEnabled: "true"
  defaultNativeRoutingPolicy: "native-rod-gpt-simp-v6-composed-primary@1"
```

The GPT variant expects `gpt-5.5` by default. If `gpt-5.5` is not available from your provider, add a LiteLLM alias under `router_settings.model_group_alias` mapping `gpt-5.5` to a GPT model you do have:

```yaml
router_settings:
  model_group_alias:
    "gpt-5.5": "gpt-5.2"
```

## OpenAI memory learning

The bundled `memory-learning` route uses Claude Sonnet 4.6. If your OpenAI account has access to GPT-6.1 Terra, you can replace that entry in `model_list` with the following configuration.

```yaml
- model_name: memory-learning
  litellm_params:
    model: openai/gpt-6.1-terra
    api_base: "os.environ/OPENAI_BASE_URL"
    api_key: "os.environ/OPENAI_API_KEY"
    timeout: 300
    allowed_openai_params: [reasoning_effort]
    additional_drop_params: [temperature, top_p, top_logprobs, logprobs]
  model_info:
    mode: responses
    supports_reasoning: true
    supports_function_calling: true
    supports_vision: true
    supports_response_schema: true
```

## Debugging LLM calls

All provider calls go through `greptile-llmproxy`. When reviews fail with model errors, inspect that service first. See [Troubleshooting](../operations/troubleshooting.md).

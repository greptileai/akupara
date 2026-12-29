{{- define "greptile.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "greptile.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "greptile.trustedCaName" -}}
{{- printf "%s-trusted-ca" (include "greptile.fullname" . | trunc 52 | trimSuffix "-") -}}
{{- end -}}

{{- define "greptile.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "greptile.labels" -}}
helm.sh/chart: {{ include "greptile.chart" . }}
app.kubernetes.io/name: {{ include "greptile.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{- define "greptile.selectorLabels" -}}
app.kubernetes.io/name: {{ include "greptile.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "greptile.serviceAccountName" -}}
{{- include "greptile.fullname" . -}}
{{- end -}}

{{- define "greptile.secretName" -}}
{{- if .Values.secrets.name -}}
{{- .Values.secrets.name -}}
{{- else -}}
{{- printf "%s-secrets" (include "greptile.fullname" .) -}}
{{- end -}}
{{- end -}}

{{- define "greptile.componentEnv" -}}
SERVICE_NAME: {{ .name | quote }}
{{- range $k, $v := .component.componentEnv }}
{{ $k }}: {{ tpl ($v | toString) $.root | quote }}
{{- end }}
{{- end }}

{{- define "greptile.nativeSecretData" }}
  DATABASE_URL: {{ include "greptile.databasePooledUrl" . | quote }}
  DIRECT_URL: {{ include "greptile.databaseUrl" . | quote }}
  VECTOR_DB_URL: {{ include "greptile.vectorDatabaseUrl" . | quote }}
  DB_PASSWORD: {{ include "greptile.databasePassword" . | quote }}
  VECTOR_DB_PASSWORD: {{ include "greptile.databasePassword" . | quote }}

  {{- with .Values.secrets.native.GREPTILE_LICENSE }}
  GREPTILE_LICENSE: {{ . | quote }}
  {{- end }}
  JWT_SECRET: {{ .Values.secrets.native.JWT_SECRET | quote }}
  TOKEN_ENCRYPTION_KEY: {{ .Values.secrets.native.TOKEN_ENCRYPTION_KEY | quote }}
  LITELLM_MASTER_KEY: {{ .Values.secrets.native.LITELLM_MASTER_KEY | quote }}
  LLM_PROXY_KEY: {{ .Values.secrets.native.LITELLM_MASTER_KEY | quote }}
  WEB_TRIGGER_SECRET: {{ .Values.secrets.native.WEB_TRIGGER_SECRET | quote }}
  HATCHET_CLIENT_TOKEN: {{ .Values.secrets.native.HATCHET_CLIENT_TOKEN | quote }}
  DB_URL: {{ include "greptile.databaseUrl" . | quote }}

  WEBHOOK_SECRET: {{ .Values.secrets.native.WEBHOOK_SECRET | quote }}
  GITHUB_WEBHOOK_SECRET: {{ .Values.secrets.native.GITHUB_WEBHOOK_SECRET | quote }}
  GITHUB_PRIVATE_KEY: {{ .Values.secrets.native.GITHUB_PRIVATE_KEY | quote }}
  GITHUB_ENTERPRISE_APP_PRIVATE_KEY: {{ .Values.secrets.native.GITHUB_PRIVATE_KEY | quote }}
  GITHUB_CLIENT_ID: {{ .Values.secrets.native.GITHUB_CLIENT_ID | quote }}
  GITHUB_CLIENT_SECRET: {{ .Values.secrets.native.GITHUB_CLIENT_SECRET | quote }}
  GITHUB_ENTERPRISE_CLIENT_ID: {{ .Values.secrets.native.GITHUB_ENTERPRISE_CLIENT_ID | quote }}
  GITHUB_ENTERPRISE_CLIENT_SECRET: {{ .Values.secrets.native.GITHUB_ENTERPRISE_CLIENT_SECRET | quote }}
  AUTH_GITHUB_ID: {{ .Values.secrets.native.AUTH_GITHUB_ID | quote }}
  AUTH_GITHUB_SECRET: {{ .Values.secrets.native.AUTH_GITHUB_SECRET | quote }}
  SMTP_PASSWORD: {{ .Values.secrets.native.SMTP_PASSWORD | quote }}

  ANTHROPIC_KEY: {{ .Values.secrets.native.ANTHROPIC_API_KEY | default .Values.secrets.native.ANTHROPIC_KEY | quote }}
  ANTHROPIC_API_KEY: {{ .Values.secrets.native.ANTHROPIC_API_KEY | default .Values.secrets.native.ANTHROPIC_KEY | quote }}
  OPENAI_KEY: {{ .Values.secrets.native.OPENAI_API_KEY | default .Values.secrets.native.OPENAI_KEY | quote }}
  OPENAI_API_KEY: {{ .Values.secrets.native.OPENAI_API_KEY | default .Values.secrets.native.OPENAI_KEY | quote }}
  AZURE_OPENAI_KEY: {{ .Values.secrets.native.AZURE_OPENAI_API_KEY | default .Values.secrets.native.AZURE_OPENAI_KEY | quote }}
  AZURE_OPENAI_API_KEY: {{ .Values.secrets.native.AZURE_OPENAI_API_KEY | default .Values.secrets.native.AZURE_OPENAI_KEY | quote }}
  AWS_ACCESS_KEY_ID: {{ .Values.secrets.native.AWS_ACCESS_KEY_ID | quote }}
  AWS_SECRET_ACCESS_KEY: {{ .Values.secrets.native.AWS_SECRET_ACCESS_KEY | quote }}

  AUTH_BOXYHQ_API_KEY: {{ .Values.secrets.native.AUTH_BOXYHQ_API_KEY | quote }}
  AUTH_BOXYHQ_SAML_ID: {{ .Values.secrets.native.AUTH_BOXYHQ_SAML_ID | quote }}
  AUTH_BOXYHQ_SAML_SECRET: {{ .Values.secrets.native.AUTH_BOXYHQ_SAML_SECRET | quote }}
  JACKSON_DB_ENCRYPTION_KEY: {{ .Values.secrets.native.JACKSON_DB_ENCRYPTION_KEY | quote }}
  JACKSON_ADMIN_CREDENTIALS: {{ .Values.secrets.native.JACKSON_ADMIN_CREDENTIALS | quote }}
  JACKSON_PUBLIC_KEY: {{ .Values.secrets.native.JACKSON_PUBLIC_KEY | quote }}
  JACKSON_PRIVATE_KEY: {{ .Values.secrets.native.JACKSON_PRIVATE_KEY | quote }}

  GF_SECURITY_ADMIN_PASSWORD: {{ .Values.secrets.native.GF_SECURITY_ADMIN_PASSWORD | quote }}

  {{- $existing := lookup "v1" "Secret" .Release.Namespace (include "greptile.secretName" .) }}
  {{- $redisPassword := .Values.secrets.native.REDIS_PASSWORD }}
  {{- if not (or $redisPassword .Values.redis.external.host) }}
  {{- if and $existing (index $existing.data "REDIS_PASSWORD") }}{{- $redisPassword = index $existing.data "REDIS_PASSWORD" | b64dec }}{{- else }}{{- $redisPassword = randAlphaNum 32 }}{{- end }}
  {{- end }}
  {{- with $redisPassword }}
  REDIS_PASSWORD: {{ . | quote }}
  {{- end }}
{{- if .Values.authV2.enabled }}

  # Generated on first install, preserved across upgrades (HYDRA_WEB_CLIENT_SECRET must stay stable).
  {{- range $key := list "CSRF_SECRET" "HYDRA_SYSTEM_SECRET" "HYDRA_WEB_CLIENT_SECRET" "HYDRA_TOKEN_HOOK_SECRET" }}
  {{- $val := "" }}
  {{- if and $existing (index $existing.data $key) }}{{- $val = index $existing.data $key | b64dec }}{{- else }}{{- $val = randAlphaNum 32 }}{{- end }}
  {{ $key }}: {{ $val | quote }}
  {{- end }}
{{- end }}
{{- end }}

{{- define "greptile.sharedSecretChecksum" -}}
{{- if eq .Values.secrets.mode "native" -}}
{{- $data := (include (print .Template.BasePath "/secret.yaml") . | fromYaml).stringData -}}
{{- range $key := list "CSRF_SECRET" "HYDRA_SYSTEM_SECRET" "HYDRA_WEB_CLIENT_SECRET" "HYDRA_TOKEN_HOOK_SECRET" -}}
{{- $_ := unset $data $key -}}
{{- end -}}
{{- $_ := set $data "REDIS_PASSWORD" .Values.secrets.native.REDIS_PASSWORD -}}
{{- toYaml $data | sha256sum -}}
{{- end -}}
{{- end -}}

{{- define "greptile.llmproxyConfigName" -}}
{{- printf "%s-llmproxy-config" (include "greptile.fullname" .) -}}
{{- end -}}

{{- define "greptile.sharedPvcName" -}}
{{- default (printf "%s-shared-workdir" (include "greptile.fullname" .)) .Values.storage.sharedWorkdir.name -}}
{{- end -}}

{{- define "greptile.knowledgeBasePvcName" -}}
{{- printf "%s-knowledge-base" (include "greptile.fullname" .) -}}
{{- end -}}

{{- define "greptile.jobsStatePvcName" -}}
{{- default (printf "%s-jobs-state" (include "greptile.fullname" .)) .Values.storage.jobsState.existingClaim -}}
{{- end -}}

{{/* Drop the chart-managed knowledge-base volume when its PVC is disabled. An explicit claimName stays. */}}
{{- define "greptile.omitManagedKnowledgeBaseVolume" -}}
{{- $vol := .vol -}}
{{- if and $vol.persistentVolumeClaim (eq ($vol.persistentVolumeClaim.storage | default "") "knowledgeBase") (not $vol.persistentVolumeClaim.claimName) (not .root.Values.storage.knowledgeBase.enabled) -}}
true
{{- end -}}
{{- end -}}

{{- define "greptile.pgbouncerName" -}}
{{- printf "%s-pgbouncer" (include "greptile.fullname" .) -}}
{{- end -}}

{{- define "greptile.redisName" -}}
{{- printf "%s-redis" (include "greptile.fullname" .) -}}
{{- end -}}

{{- define "greptile.redisHost" -}}
{{- .Values.redis.external.host | default (include "greptile.redisName" .) -}}
{{- end -}}

{{- define "greptile.componentName" -}}
{{- printf "%s-%s" (include "greptile.fullname" .root) .name -}}
{{- end -}}

{{- define "greptile.componentImage" -}}
{{- $root := .root -}}
{{- $comp := .component -}}
{{- if contains "/" $comp.image.repository -}}
{{- printf "%s:%s" $comp.image.repository (default $root.Values.global.tag $comp.image.tag) -}}
{{- else -}}
{{- printf "%s/%s:%s" $root.Values.global.registry $comp.image.repository (default $root.Values.global.tag $comp.image.tag) -}}
{{- end -}}
{{- end -}}

{{- define "greptile.image" -}}
{{- $root := .root -}}
{{- $repository := .repository -}}
{{- $tag := .tag -}}
{{- if contains "/" $repository -}}
{{- printf "%s:%s" $repository (default $root.Values.global.tag $tag) -}}
{{- else -}}
{{- printf "%s/%s:%s" $root.Values.global.registry $repository (default $root.Values.global.tag $tag) -}}
{{- end -}}
{{- end -}}

{{- define "greptile.githubEnterpriseApiUrl" -}}
{{- if .Values.github.enterpriseApiUrl -}}
{{- .Values.github.enterpriseApiUrl -}}
{{- else -}}
{{- printf "%s/api/v3/" (trimSuffix "/" .Values.github.enterpriseUrl) -}}
{{- end -}}
{{- end -}}

{{- define "greptile.databaseHost" -}}
{{- if .Values.postgres.enabled -}}
{{ include "postgresql.v1.primary.fullname" .Subcharts.postgres }}
{{- else -}}
{{ .Values.externalDatabase.host }}
{{- end -}}
{{- end -}}

{{- define "greptile.databasePort" -}}
{{- if .Values.postgres.enabled -}}
{{ .Values.postgres.primary.service.port | toString }}
{{- else -}}
{{ .Values.externalDatabase.port | toString }}
{{- end -}}
{{- end -}}

{{- define "greptile.databaseUser" -}}
{{- if .Values.postgres.enabled -}}
{{ .Values.postgres.auth.username }}
{{- else -}}
{{ .Values.externalDatabase.user }}
{{- end -}}
{{- end -}}

{{- define "greptile.databasePassword" -}}
{{- if .Values.postgres.enabled -}}
{{ .Values.postgres.auth.postgresPassword }}
{{- else -}}
{{ .Values.externalDatabase.password }}
{{- end -}}
{{- end -}}

{{- define "greptile.databaseName" -}}
{{- if .Values.postgres.enabled -}}
{{ .Values.postgres.auth.database }}
{{- else -}}
{{ .Values.externalDatabase.database }}
{{- end -}}
{{- end -}}

{{- define "greptile.vectorDatabaseName" -}}
{{- if .Values.postgres.enabled -}}
vector
{{- else -}}
{{ .Values.externalDatabase.vectorDatabase }}
{{- end -}}
{{- end -}}

{{- define "greptile.databaseUrl" -}}
{{- printf "postgresql://%s:%s@%s:%s/%s" (include "greptile.databaseUser" .) (include "greptile.databasePassword" .) (include "greptile.databaseHost" .) (include "greptile.databasePort" .) (include "greptile.databaseName" .) -}}
{{- end -}}

{{- define "greptile.databasePooledHost" -}}
{{- if .Values.pgbouncer.enabled -}}
{{ include "greptile.pgbouncerName" . }}
{{- else -}}
{{ include "greptile.databaseHost" . }}
{{- end -}}
{{- end -}}

{{- define "greptile.databasePooledPort" -}}
{{- if .Values.pgbouncer.enabled -}}
{{ .Values.pgbouncer.service.port | toString }}
{{- else -}}
{{ include "greptile.databasePort" . }}
{{- end -}}
{{- end -}}

{{- define "greptile.databasePooledUrl" -}}
{{- printf "postgresql://%s:%s@%s:%s/%s" (include "greptile.databaseUser" .) (include "greptile.databasePassword" .) (include "greptile.databasePooledHost" .) (include "greptile.databasePooledPort" .) (include "greptile.databaseName" .) -}}
{{- end -}}

{{- define "greptile.vectorDatabaseUrl" -}}
{{- printf "postgresql://%s:%s@%s:%s/%s" (include "greptile.databaseUser" .) (include "greptile.databasePassword" .) (include "greptile.databaseHost" .) (include "greptile.databasePort" .) (include "greptile.vectorDatabaseName" .) -}}
{{- end -}}

{{- define "greptile.hydraTokenHookUrl" -}}
{{- if .Values.authV2.hookUrl -}}
{{- .Values.authV2.hookUrl -}}
{{- else -}}
{{- printf "http://%s:%v/api/hooks/token" (include "greptile.componentName" (dict "root" . "name" "auth-v2")) (index .Values.components "auth-v2").service.port -}}
{{- end -}}
{{- end -}}

{{- define "greptile.lgtmName" -}}
{{- printf "%s-lgtm" (include "greptile.fullname" .) -}}
{{- end -}}

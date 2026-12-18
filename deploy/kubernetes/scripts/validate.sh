#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHART_DIR="$ROOT_DIR/charts/greptile"
PROFILES_DIR="$ROOT_DIR/charts/profiles"

if ! command -v helm >/dev/null 2>&1; then
  echo "helm is required for validation but was not found in PATH"
  exit 127
fi

helm dependency update "$CHART_DIR"
helm lint "$CHART_DIR"
helm template greptile "$CHART_DIR" -f "$PROFILES_DIR/values.user.example.yaml" >/dev/null

checksums() {
  helm template greptile "$CHART_DIR" -f "$PROFILES_DIR/values.user.example.yaml" "$@" \
    | awk '/^kind: /{kind=$2} /^  name: /{name=$2} /checksum\//{print kind, name, $1, $2}'
}

baseline="$(checksums)"
if [[ "$(checksums)" != "$baseline" ]]; then
  echo "Pod checksums changed between two identical renders"
  exit 1
fi

moved="$(diff <(echo "$baseline") <(checksums --set-string components.worker.componentEnv.VALIDATE_CHECKSUM=1) | grep '^>' | cut -d' ' -f2-4 || true)"
if [[ "$moved" != "Deployment greptile-worker checksum/component-env:" ]]; then
  echo "A worker componentEnv change should move only the worker component-env checksum, but moved: $moved"
  exit 1
fi

check_web_backend() {
  local expected="$1" actual
  shift
  actual="$(helm template greptile "$CHART_DIR" -f "$PROFILES_DIR/values.user.example.yaml" \
    --show-only templates/deployment-components.yaml "$@" | awk '
      /^  name: / { web = ($2 == "greptile-web") }
      web && /- name: REVIEW_BACKEND$/ { getline; print $2 }
    ')"
  if [[ "$actual" != "$expected" ]]; then
    echo "Expected web REVIEW_BACKEND ${expected:-unset}, got ${actual:-unset}"
    exit 1
  fi
}

worker_backend="components.worker.extraEnv.REVIEW_BACKEND=kubernetes"
check_web_backend ''
check_web_backend '"kubernetes"' --set-string "$worker_backend"
check_web_backend '"bwrap"' --set-string "$worker_backend" --set-string components.web.extraEnv.REVIEW_BACKEND=bwrap
check_web_backend '""' --set-string "$worker_backend" --set-string components.web.extraEnv.REVIEW_BACKEND=

echo "Helm validation passed"

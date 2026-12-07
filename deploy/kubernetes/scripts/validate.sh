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

echo "Helm validation passed"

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

# Exercise CA opt-in without changing the existing mounts or manual CA configuration.
ca_dir="$(mktemp -d)"
trap 'rm -rf "$ca_dir"' EXIT
printf '%s\n' '-----BEGIN CERTIFICATE-----' 'QUJD' '-----END CERTIFICATE-----' > "$ca_dir/ca.pem"
helm template greptile "$CHART_DIR" -f "$PROFILES_DIR/values.user.example.yaml" > "$ca_dir/default.yaml"
if grep -q 'name: greptile-trusted-ca' "$ca_dir/default.yaml"; then
  echo "Default chart unexpectedly creates a trusted CA ConfigMap"
  exit 1
fi
helm template greptile "$CHART_DIR" -f "$PROFILES_DIR/values.user.example.yaml" \
  --set-file "customCA.pem=$ca_dir/ca.pem" --set customCA.sandboxNamespace=selfhost-sandboxes > "$ca_dir/enabled.yaml"
helm template greptile "$CHART_DIR" --namespace selfhost --set-file "customCA.pem=$ca_dir/ca.pem" \
  --set customCA.sandboxNamespace=selfhost-sandboxes --show-only templates/configmap-trusted-ca.yaml > "$ca_dir/configmaps.yaml"
for namespace in selfhost selfhost-sandboxes; do
  grep -q "namespace: \"$namespace\"" "$ca_dir/configmaps.yaml" || { echo "Missing CA ConfigMap in $namespace"; exit 1; }
done
for expected in 'name: prepare-ca' 'name: NODE_EXTRA_CA_CERTS' 'name: GIT_SSL_CAINFO' 'name: REQUESTS_CA_BUNDLE' 'mountPath: /etc/greptile-ca' 'mountPath: /var/lib/greptile/artifacts'; do
  grep -q "$expected" "$ca_dir/enabled.yaml" || { echo "Missing expected CA or existing mount: $expected"; exit 1; }
done
helm template greptile "$CHART_DIR" --set components.worker.extraEnv.NODE_EXTRA_CA_CERTS=/existing-ca.pem > /dev/null
if helm template greptile "$CHART_DIR" --set-file "customCA.pem=$ca_dir/ca.pem" \
  --set components.worker.extraEnv.NODE_EXTRA_CA_CERTS=/existing-ca.pem > /dev/null 2>&1; then
  echo "Conflicting manual CA setting was unexpectedly accepted"
  exit 1
fi
if helm template greptile "$CHART_DIR" --set customCA.pem=invalid > /dev/null 2>&1; then
  echo "Invalid CA PEM was unexpectedly accepted"
  exit 1
fi

echo "Helm validation passed"

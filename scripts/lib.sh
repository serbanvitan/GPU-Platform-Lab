#!/usr/bin/env bash
# Shared helpers for the GPU Platform Lab scripts.
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-gpu-platform-lab}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export CLUSTER_NAME REPO_ROOT

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m ok\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m !!\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merr\033[0m %s\n' "$*" >&2; exit 1; }

need() {
  command -v "$1" >/dev/null 2>&1 || die "'$1' is not installed. Run 'make doctor' for install hints."
}

cluster_exists() {
  grep -qx "$CLUSTER_NAME" <<<"$(kind get clusters 2>/dev/null)"
}

kctx() {
  kubectl --context "kind-${CLUSTER_NAME}" "$@"
}

# Wait until Kueue's controller (and with it, its admission webhook) is ready.
wait_for_kueue() {
  local deadline=$((SECONDS + 300))
  until kctx -n kueue-system get deploy/kueue-controller-manager >/dev/null 2>&1; do
    [ "$SECONDS" -gt "$deadline" ] && die "Kueue was not installed"
    sleep 5
  done
  kctx -n kueue-system rollout status deploy/kueue-controller-manager --timeout=300s >/dev/null
  kctx wait --for=condition=Established crd/clusterqueues.kueue.x-k8s.io crd/localqueues.kueue.x-k8s.io --timeout=60s >/dev/null
}

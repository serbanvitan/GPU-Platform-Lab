#!/usr/bin/env bash
# Create the local cluster, install Argo CD, and hand the rest to GitOps.
#
#   GITOPS_MODE=git    (default) Argo CD syncs gitops/apps from GitHub, main branch
#   GITOPS_MODE=local  apply the platform manifests from this checkout directly;
#                      used by CI on pull requests, and handy before you push
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

GITOPS_MODE="${GITOPS_MODE:-git}"

need docker; need kind; need kubectl
docker info >/dev/null 2>&1 || die "Docker is not running"

if cluster_exists; then
  ok "cluster '$CLUSTER_NAME' already exists"
else
  log "creating kind cluster '$CLUSTER_NAME' (1 control plane, 3 workers)"
  kind create cluster --name "$CLUSTER_NAME" --config "$REPO_ROOT/cluster/kind-config.yaml" --wait 120s
fi

log "installing Argo CD"
kctx apply --server-side --force-conflicts -k "$REPO_ROOT/gitops/bootstrap/argocd" >/dev/null
kctx -n argocd rollout status deploy/argocd-server --timeout=300s >/dev/null
kctx -n argocd rollout status deploy/argocd-repo-server --timeout=300s >/dev/null
kctx -n argocd rollout status statefulset/argocd-application-controller --timeout=300s >/dev/null
ok "Argo CD is running"

case "$GITOPS_MODE" in
  git)
    log "handing the cluster to Argo CD (app of apps from GitHub, branch main)"
    kctx apply -f "$REPO_ROOT/gitops/bootstrap/root-app.yaml" >/dev/null
    ;;
  local)
    log "applying platform manifests from this checkout (no Git sync)"
    kctx apply -k "$REPO_ROOT/gitops/platform/system" >/dev/null
    # Applications whose source is an external chart, not this repo, work the
    # same in both modes, so Argo CD installs them here too.
    kctx apply -f "$REPO_ROOT/gitops/apps/fake-gpu-operator.yaml" >/dev/null
    kctx apply -f "$REPO_ROOT/gitops/apps/kueue.yaml" >/dev/null
    # Queues and tenants use Kueue's CRDs and webhook, so Kueue must be ready first.
    log "waiting for Kueue"
    wait_for_kueue
    kctx apply -k "$REPO_ROOT/gitops/platform/kueue" >/dev/null
    kctx apply -k "$REPO_ROOT/gitops/platform/tenants" >/dev/null
    ;;
  *) die "GITOPS_MODE must be 'git' or 'local'" ;;
esac

ok "platform is up. Next: 'make verify', then 'make argocd-ui' to open the dashboard"

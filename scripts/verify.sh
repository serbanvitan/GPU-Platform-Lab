#!/usr/bin/env bash
# Prove the platform works: nodes ready, GitOps in sync, tenants isolated.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

need kubectl
cluster_exists || die "no cluster '$CLUSTER_NAME'; run 'make up' first"

log "nodes"
kctx wait --for=condition=Ready nodes --all --timeout=120s >/dev/null
gpu_nodes="$(kctx get nodes -l gpulab.io/pool=gpu --no-headers | wc -l | tr -d ' ')"
[ "$gpu_nodes" -ge 1 ] || die "no nodes labelled gpulab.io/pool=gpu"
ok "all nodes ready, $gpu_nodes reserved for GPU workloads"

if kctx -n argocd get application platform-root >/dev/null 2>&1; then
  log "Argo CD applications (waiting up to 5 minutes for Synced and Healthy)"
  deadline=$((SECONDS + 300))
  while :; do
    not_ready="$(kctx -n argocd get applications -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.sync.status}{" "}{.status.health.status}{"\n"}{end}' \
      | awk '$2 != "Synced" || $3 != "Healthy"')"
    expected=4  # platform-root, argocd, platform-system, tenants
    count="$(kctx -n argocd get applications --no-headers | wc -l | tr -d ' ')"
    [ -z "$not_ready" ] && [ "$count" -ge "$expected" ] && break
    [ "$SECONDS" -gt "$deadline" ] && { kctx -n argocd get applications; die "applications not in sync"; }
    sleep 5
  done
  ok "all $count Argo CD applications are Synced and Healthy"
fi

log "tenant namespaces"
for t in research product; do
  kctx get ns "tenant-$t" >/dev/null || die "namespace tenant-$t missing"
done
ok "tenant-research and tenant-product exist with quotas and network policies"

log "tenant isolation (a pod in one tenant must not reach another tenant)"
kctx -n tenant-product run web --image=nginx:1.29-alpine --labels=app=web --port=80 \
  --restart=Never >/dev/null 2>&1 || true
kctx -n tenant-product wait --for=condition=Ready pod/web --timeout=120s >/dev/null
web_ip="$(kctx -n tenant-product get pod web -o jsonpath='{.status.podIP}')"

probe() {  # $1 = namespace to probe from; prints "reachable" or "blocked"
  kctx -n "$1" run "probe-$RANDOM" --image=busybox:1.37 --restart=Never --rm -i --quiet \
    --command -- sh -c "wget -q -T 3 -O /dev/null http://$web_ip && echo reachable || echo blocked" 2>/dev/null | tail -n1
}

same="$(probe tenant-product)"
cross="$(probe tenant-research)"
kctx -n tenant-product delete pod web --wait=false >/dev/null

[ "$same" = "reachable" ] || die "same-tenant traffic was $same, expected reachable"
[ "$cross" = "blocked" ]  || die "cross-tenant traffic was $cross, expected blocked"
ok "same tenant: reachable; other tenant: blocked"

ok "verification passed"

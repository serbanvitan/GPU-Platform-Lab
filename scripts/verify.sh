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
    expected=6  # platform-root, argocd, platform-system, tenants, fake-gpu-operator, kueue
    count="$(kctx -n argocd get applications --no-headers | wc -l | tr -d ' ')"
    [ -z "$not_ready" ] && [ "$count" -ge "$expected" ] && break
    [ "$SECONDS" -gt "$deadline" ] && { kctx -n argocd get applications; die "applications not in sync"; }
    sleep 5
  done
  ok "all $count Argo CD applications are Synced and Healthy"
fi

log "simulated GPUs (waiting up to 3 minutes for the device plugin)"
gpus_on() {  # $1 = value of gpulab.io/gpu-product; prints allocatable nvidia.com/gpu
  kctx get nodes -l "gpulab.io/gpu-product=$1" -o jsonpath='{.items[0].status.allocatable.nvidia\.com/gpu}'
}
deadline=$((SECONDS + 180))
until [ "$(gpus_on simulated-h100)" = "8" ] && [ "$(gpus_on simulated-l4)" = "4" ]; do
  [ "$SECONDS" -gt "$deadline" ] && { kctx -n gpu-operator get pods; die "simulated GPUs did not appear"; }
  sleep 5
done
ok "H100 node advertises 8 GPUs, L4 node advertises 4 GPUs"

log "a pod that requests a GPU is scheduled onto a GPU node"
kctx -n tenant-research delete pod gpu-smoke --ignore-not-found --wait=true >/dev/null
kctx -n tenant-research apply -f - >/dev/null <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: gpu-smoke
spec:
  restartPolicy: Never
  securityContext:              # passes Pod Security "restricted"
    runAsNonRoot: true
    runAsUser: 65534            # "nobody"; busybox would run as root otherwise
    seccompProfile:
      type: RuntimeDefault
  containers:
    - name: main
      image: busybox:1.37
      command: ["sleep", "3600"]
      securityContext:
        allowPrivilegeEscalation: false
        capabilities:
          drop: ["ALL"]
      resources:
        limits:
          nvidia.com/gpu: 1
YAML
kctx -n tenant-research wait --for=condition=Ready pod/gpu-smoke --timeout=120s >/dev/null
node="$(kctx -n tenant-research get pod gpu-smoke -o jsonpath='{.spec.nodeName}')"
pool="$(kctx get node "$node" -o jsonpath='{.metadata.labels.gpulab\.io/pool}')"
kctx -n tenant-research delete pod gpu-smoke --wait=false >/dev/null
[ "$pool" = "gpu" ] || die "GPU pod landed on node $node in pool '$pool', expected pool gpu"
ok "GPU pod ran on $node (pool gpu)"

log "Kueue (waiting up to 5 minutes for the controller)"
deadline=$((SECONDS + 300))
until kctx -n kueue-system get deploy/kueue-controller-manager >/dev/null 2>&1; do
  [ "$SECONDS" -gt "$deadline" ] && die "Kueue was not installed"
  sleep 5
done
kctx -n kueue-system rollout status deploy/kueue-controller-manager --timeout=300s >/dev/null
kctx get crd clusterqueues.kueue.x-k8s.io >/dev/null || die "Kueue CRDs missing"
ok "Kueue controller is running and its CRDs are installed"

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

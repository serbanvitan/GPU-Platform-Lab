# AGENTS.md

Instructions for AI coding agents (Claude Code, Codex, Copilot, Cursor and others) working in this repository. Humans should start with [README.md](README.md); this file is the operational guide: what the project is, where things live, how to change them safely, and how to prove a change works.

## Project in one paragraph

GPU Platform Lab is a multi-tenant Kubernetes platform for AI workloads, built as a portfolio project for platform and AI infrastructure engineering. It shares GPUs fairly between tenants (Kueue), serves LLMs behind a metered and authenticated gateway (vLLM plus an LLM gateway), and reports GPU health, utilization and cost per tenant. It is local-first: development happens on a kind cluster with simulated GPUs, and real GPUs are rented only in phases 3 and 4. Keeping cloud cost near zero is a design goal, not an accident.

## Current state

- **Done: phase 0.** Local kind cluster, Argo CD GitOps (app of apps), two isolated tenants, CI with an end-to-end test.
- **Done: phase 1.** The fake GPU operator gives the `simulated-h100` node 8 GPUs and the `simulated-l4` node 4. Kueue 0.21.2 has GPU flavors `h100` and `l4`, a ClusterQueue per tenant in cohort `gpu-pool` (research 6 H100 + 2 L4, product 2 H100 + 2 L4) with reclaim by preemption, and a LocalQueue `gpu` per tenant. Demos: `examples/gpu-sharing` (borrow and reclaim) and `examples/gang-scheduling` (all-or-nothing admission). ADR 0005 explains the choice. Optional later: KWOK to scale to hundreds of simulated nodes.
- **Next: phase 2.** LLM serving on CPU with vLLM, and the tenant gateway.
- Later phases are listed in the README roadmap. Do not build ahead of the current phase unless asked.

## Repository map

| Path | What it is | Edit when |
| --- | --- | --- |
| `cluster/kind-config.yaml` | Local cluster: 1 control plane, 1 `system` worker, 2 `gpu` workers | Changing node count or node labels |
| `gitops/bootstrap/argocd/` | Argo CD install, pinned to v3.6.7, plus `repositories.yaml` declaring OCI Helm registries | Upgrading Argo CD or adding a chart registry |
| `gitops/bootstrap/root-app.yaml` | The only Application applied by hand; it syncs `gitops/apps/` | Almost never |
| `gitops/apps/` | One Argo CD Application per platform component. `fake-gpu-operator.yaml` installs an external chart with its values inline | Adding or removing a component |
| `gitops/platform/kueue/` | Kueue ResourceFlavors (GPU types) and one ClusterQueue per tenant (GPU quotas, cohort, preemption) | Changing GPU quotas or adding a GPU type |
| `gitops/platform/system/` | Platform namespaces (`gpulab-system`, `gpulab-observability`) | Adding platform namespaces |
| `gitops/platform/tenants/base/` | What every tenant gets: namespace, quota, limits, network policies, RBAC | Changing isolation for all tenants |
| `gitops/platform/tenants/<name>/` | One tenant: sets namespace `tenant-<name>`, label and RBAC group | Adding or changing one tenant |
| `scripts/` | Bash entry points; `lib.sh` holds shared helpers | Changing how the platform is brought up or tested |
| `examples/` | Hands-on demos with a README each: `gpu-sharing` (borrow and reclaim), `gang-scheduling` (all-or-nothing) | Adding a demo of a new capability |
| `docs/decisions/` | Architecture decision records (ADRs) | Any decision a reviewer would ask "why?" about |
| `.github/workflows/ci.yaml` | Lint, schema validation, end-to-end test on kind | Adding checks |

## Commands

Run everything from the repository root. All targets are thin wrappers over `scripts/*.sh`.

| Command | What it does | Needs a cluster |
| --- | --- | --- |
| `make doctor` | Checks Docker, kind, kubectl, make, Docker memory | No |
| `make validate` | yamllint, renders every kustomization, kubeconform schema check | No |
| `shellcheck -x scripts/*.sh` | Lints the scripts (CI runs this) | No |
| `make up` | Creates the cluster, installs Argo CD, applies the root app (syncs from GitHub `main`) | Creates one |
| `make up-local` | Same, but applies manifests from the working tree instead of Git | Creates one |
| `make verify` | Nodes ready, Argo CD apps Synced and Healthy, simulated GPUs advertised, a GPU pod scheduled, cross-tenant traffic blocked | Yes |
| `make argocd-ui` | Port-forwards Argo CD to http://localhost:8080 and prints the admin password | Yes |
| `make down` | Deletes the cluster | No |

The kube context is always `kind-gpu-platform-lab`. Scripts call `kubectl --context kind-gpu-platform-lab` through the `kctx` helper; do the same instead of relying on the current context.

## How to verify a change

1. Always: `make validate` and `shellcheck -x scripts/*.sh`. Both must pass with no warnings.
2. If you changed anything that runs in the cluster and Docker is available: `make up-local && make verify`, then `make down`.
3. If Docker is not available (some sandboxes, or cgroup v1 hosts where kind cannot start), say so explicitly and rely on CI, which runs the full end-to-end test on every pull request. Never claim a cluster test passed if it did not run.

## Rules and invariants

- **GitOps only.** Every in-cluster component is added as an Application in `gitops/apps/` pointing at a path in this repo. Do not add `kubectl apply` or `helm install` steps to scripts for platform components; `scripts/up.sh` only bootstraps Argo CD and the root app.
- **Pin versions.** Images, Helm charts and remote manifests use exact versions (for example `v3.6.7`), never `latest` or `stable`.
- **Tenants share one base.** Isolation changes go in `gitops/platform/tenants/base/` so every tenant stays identical. Per-tenant directories only set the namespace, the `gpulab.io/tenant` label and the RBAC group.
- **GPU jobs go through Kueue.** A Job joins a tenant queue with the label `kueue.x-k8s.io/queue-name: gpu`. Kueue API is `kueue.x-k8s.io/v1beta2` (the cohort field is `cohortName`).
- **No GPU limits in ResourceQuota.** GPU admission belongs to Kueue (phase 1), which supports borrowing and preemption. See ADR 0003.
- **Labels use the `gpulab.io/` prefix**: `gpulab.io/pool` (`system` or `gpu`), `gpulab.io/tenant`, `gpulab.io/managed-by`, `gpulab.io/gpu-product`.
- **Namespaces:** platform components in `gpulab-*`, tenants in `tenant-<name>`, Argo CD in `argocd`.
- **Network policies are default-deny.** Anything that must cross a namespace boundary (for example the phase 2 gateway reaching tenant model servers) needs an explicit, narrow policy and a line in `make verify` that proves it.
- **Bash style:** `#!/usr/bin/env bash`, source `scripts/lib.sh` (which sets `set -euo pipefail`), use `log`, `ok`, `warn`, `die` for output, `need <bin>` for prerequisites. Scripts must be idempotent: running `make up` twice is safe.
- **YAML style:** 2-space indent, LF line endings (`.gitattributes` enforces this), must pass `yamllint -s`.
- **No secrets in the repo.** Credentials come from the environment or Kubernetes Secrets created at runtime. Terraform state and `*.tfvars` are gitignored.
- **Cost guardrails** (phases 3 and 4): any cloud resource must be created and destroyed by Terraform, use spot or preemptible capacity, and scale GPU node pools to zero when idle.

## Recipes

### Add a tenant

1. Copy `gitops/platform/tenants/product/` to `gitops/platform/tenants/<name>/`.
2. In its `kustomization.yaml`, change `tenant-product` to `tenant-<name>`, the `gpulab.io/tenant` label, and the RBAC group `gpulab:tenant-<name>:editors`.
3. Add `- <name>` to `gitops/platform/tenants/kustomization.yaml`.
4. Run `make validate`. If the tenant should be covered by the isolation test, extend `scripts/verify.sh`.

### Add a platform component

1. Put its manifests (a kustomization, or a Helm chart referenced from an Application) under `gitops/platform/<component>/`, with versions pinned.
2. Add `gitops/apps/<component>.yaml`, an Application with automated sync, copying `gitops/apps/platform-system.yaml`. Use the `argocd.argoproj.io/sync-wave` annotation if it must start before or after others (Argo CD is -10, namespaces 0, tenants 10).
3. In `scripts/up.sh`, add it to the `local` branch so `make up-local` and CI on pull requests apply it. A component from this repo is applied with `kubectl apply -k <path>`. A component from an external chart is applied as its Application file, because it does not depend on this repo being pushed. A chart from an OCI registry also needs an entry in `gitops/bootstrap/argocd/repositories.yaml`.
4. In `scripts/verify.sh`, raise the expected Application count and add a check that the component actually works, not just that its pods run.
5. If the choice is not obvious, add an ADR in `docs/decisions/` (next number, same format: Status, Context, Decision, Consequences).
6. Update the README roadmap status if the change completes part of a phase.

## Gotchas

- `make up` makes Argo CD sync from `main` on GitHub. Unpushed or unmerged changes do not appear in the cluster; use `make up-local` for those.
- kind needs cgroup v2. Docker Desktop with WSL2, recent Linux and GitHub Actions runners all qualify.
- On Windows, run the scripts inside WSL2, from a clone in the Linux file system, not from OneDrive or `/mnt/c`. See `docs/windows-setup.md`.
- Argo CD manages itself through `gitops/apps/argocd.yaml` with `prune: false`, so removing something from the Argo CD kustomization will not delete it from the cluster automatically.
- Simulated GPUs only exist on nodes labelled `gpulab.io/gpu-product` with a value that matches a pool in `gitops/apps/fake-gpu-operator.yaml`. Real GPU nodes (phase 3) must not carry that label.
- The isolation test in `make verify` pulls `nginx:1.29-alpine` and `busybox:1.37` from Docker Hub.

## Definition of done

A change is done when `make validate` and shellcheck pass, `make verify` passes (locally or in CI), the README and this file still describe the repository accurately, and any new design choice has an ADR. Commit messages use the imperative mood and say which phase they belong to, for example `Phase 1: add Kueue with per-tenant ClusterQueues`.

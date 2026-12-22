# GPU Platform Lab

[![ci](https://github.com/serbanvitan/GPU-Platform-Lab/actions/workflows/ci.yaml/badge.svg)](https://github.com/serbanvitan/GPU-Platform-Lab/actions/workflows/ci.yaml)

A multi-tenant Kubernetes platform for AI workloads: it shares GPUs fairly between teams, serves LLMs behind a secure and metered gateway, and shows GPU health, utilization and cost per tenant.

It is built local-first. Most of the platform runs on a laptop with simulated GPUs, and real GPUs are rented by the hour only where they are needed, so the whole project costs tens of dollars, not thousands.

## Architecture

```mermaid
flowchart TB
    T[Tenants<br/>teams and apps, each with a GPU quota]
    GW[LLM gateway<br/>OAuth 2.0/JWT, per-tenant keys,<br/>token rate limits, metering]
    Q[Job queue: Kueue<br/>quotas, borrowing, preemption,<br/>gang admission]
    INF[Inference: vLLM<br/>autoscaled on queue depth]
    TR[Training and batch jobs<br/>PyTorch DDP, checkpoint and requeue]
    subgraph POOLS[GPU node pools, NVIDIA GPU Operator]
        L[Laptop: simulated GPUs]
        VM[Rented VM: 1 consumer GPU]
        GKE[GKE: spot L4 nodes, scale from zero]
    end
    OBS[Observability and cost<br/>Prometheus, Grafana, DCGM, SLOs, chargeback]
    DEL[Platform delivery<br/>Argo CD GitOps, Terraform, GitHub Actions]

    T -->|API requests| GW --> INF --> POOLS
    T -->|jobs| Q --> TR --> POOLS
    POOLS -->|metrics| OBS
    DEL -->|provisions| POOLS
```

## Roadmap

| Phase | What it adds | Runs on | Status |
| --- | --- | --- | --- |
| 0. Foundation | Local cluster, GitOps with Argo CD, tenant isolation, CI with an end-to-end test | Laptop | Done |
| 1. Simulated GPUs and fair scheduling | Fake GPU operator, Kueue quotas per GPU type, borrowing, preemption, gang admission (KWOK scale test optional) | Laptop | Done |
| 2. LLM serving and tenant gateway | vLLM on CPU, gateway with OAuth/JWT, per-tenant keys, token rate limits, KEDA | Laptop | Next |
| 3. First real GPU | Terraform, k3s, NVIDIA GPU Operator, time-slicing, DCGM dashboards, benchmarks | Rented GPU VM | Planned |
| 4. Multi-node GPU cluster | GKE spot L4 node pool from zero, multi-node PyTorch, spot interruption handling | GKE | Planned |
| 5. Observability, cost, polish | Per-tenant GPU-hour chargeback, idle-GPU reaper, SLOs, chaos drills | Laptop | Planned |

## Quickstart

You need Docker (with at least 6 GiB of memory), [kind](https://kind.sigs.k8s.io/docs/user/quick-start/#installation), [kubectl](https://kubernetes.io/docs/tasks/tools/) and make. On Windows, run everything inside WSL2; see [docs/windows-setup.md](docs/windows-setup.md).

```bash
make doctor     # check prerequisites
make up         # create the cluster; Argo CD syncs the platform from this repo
make verify     # nodes ready, Argo CD apps Synced and Healthy, tenants isolated
make argocd-ui  # dashboard on http://localhost:8080
make down       # delete everything
```

`make up` syncs from the `main` branch on GitHub. To try changes before you push them, use `make up-local`, which applies the manifests from your checkout instead.

## What phases 0 and 1 give you

- **A 4-node kind cluster**: a control plane, one `system` worker, and two workers labelled `gpulab.io/pool=gpu` that receive simulated GPUs in phase 1.
- **GitOps from day one**: one root Argo CD Application ("app of apps") owns everything else, including Argo CD itself. The cluster is whatever `main` says.
- **Tenant isolation**: each tenant gets a namespace with CPU and memory quotas, default limits, Pod Security Admission, RBAC for its own group, and default-deny network policies.
- **Simulated GPUs** (phase 1): the fake GPU operator makes one worker look like an 8x H100 node and the other a 4x L4 node, with no GPU hardware.
- **Fair GPU sharing with Kueue** (phase 1): each tenant has a guaranteed quota per GPU type, borrows idle GPUs from the other tenant, and gets its own back by preemption. Multi-pod jobs are admitted all together or not at all. Try it with the demos in [examples/gpu-sharing](examples/gpu-sharing) and [examples/gang-scheduling](examples/gang-scheduling).
- **A test that proves it**: `make verify` starts a web server in one tenant and checks that the same tenant can reach it and the other tenant cannot. It also checks both nodes advertise their GPUs and that a pod asking for `nvidia.com/gpu: 1` lands on a GPU node. CI runs the same test on a fresh kind cluster for every pull request.

## Repository layout

```text
cluster/                 kind cluster definition
gitops/bootstrap/        Argo CD install and the root Application
gitops/apps/             one Argo CD Application per platform component
gitops/platform/system/  platform namespaces
gitops/platform/tenants/ tenant base and one directory per tenant
scripts/                 up, verify, down, doctor, validate
docs/decisions/          architecture decision records
AGENTS.md                guide for AI coding agents
```

## Working on this repo with AI agents

[AGENTS.md](AGENTS.md) is the guide for AI coding agents: repository map, commands, invariants, step-by-step recipes and the definition of done. `CLAUDE.md` points Claude Code to the same file.

## Design decisions

- [0001: Local first, on kind](docs/decisions/0001-local-first-kind.md)
- [0002: GitOps with an Argo CD app of apps](docs/decisions/0002-gitops-app-of-apps.md)
- [0003: Tenant isolation baseline](docs/decisions/0003-tenant-isolation-baseline.md)
- [0004: Simulated GPUs with the fake GPU operator](docs/decisions/0004-simulated-gpus.md)
- [0005: Kueue for GPU quotas, sharing and gang admission](docs/decisions/0005-kueue-for-gpu-quotas.md)

## License

[MIT](LICENSE)

# 0004: Simulated GPUs with the fake GPU operator

## Status

Accepted, phase 1.

## Context

Scheduling, quotas, fair sharing and GPU dashboards all depend on nodes that advertise `nvidia.com/gpu`. Renting GPUs to develop that logic would cost money for work that never uses the GPU itself.

## Decision

Install the [fake GPU operator](https://github.com/run-ai/fake-gpu-operator) (Run:ai, now NVIDIA), chart 0.2.1, through Argo CD. It runs a device plugin that advertises GPUs on labelled nodes the same way the real NVIDIA device plugin does, so the Kubernetes scheduler and later Kueue cannot tell the difference.

Two pools, selected by the existing node label `gpulab.io/gpu-product`:

| Pool | Simulated product | GPUs per node | Memory per GPU |
| --- | --- | --- | --- |
| `simulated-h100` | NVIDIA-H100-80GB-HBM3 | 8 | 81,559 MiB |
| `simulated-l4` | NVIDIA-L4 | 4 | 23,034 MiB |

Two different products on purpose: phase 1 will give tenants quotas per GPU type, as real platforms do for expensive training GPUs and cheaper inference GPUs.

The chart is pulled from `ghcr.io` as an OCI Helm chart, declared in `gitops/bootstrap/argocd/repositories.yaml`. Its values live inline in the Application, so the same file works with `make up` and `make up-local`.

## Consequences

- 12 GPUs to schedule against on a laptop, for free; KWOK will scale this to hundreds of nodes later in phase 1.
- Simulated GPUs run no CUDA code and have no real performance, so benchmarks wait for phases 3 and 4.
- The operator only touches labelled nodes, so real GPU nodes can join the same cluster later without conflict.

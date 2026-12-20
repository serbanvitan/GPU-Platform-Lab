# 0001: Local first, on kind

## Status

Accepted, phase 0.

## Context

GPUs are the most expensive part of an AI platform, and most of what a platform team builds around them does not need a GPU to develop: scheduling policy, quotas, tenancy, gateways, GitOps, observability plumbing. Renting GPUs while writing YAML wastes money.

## Decision

Develop on a local kind cluster. Simulate GPUs in phase 1 with the fake GPU operator and KWOK. Rent real GPUs only in phases 3 and 4, for work that genuinely needs one (driver and operator install, time-slicing, DCGM metrics, real inference benchmarks, multi-node jobs).

kind over minikube or k3d: kind runs multi-node clusters as containers with one config file, is what Kubernetes itself uses for its CI, and runs unchanged in GitHub Actions, so the laptop and CI share one code path.

## Consequences

- The whole platform up to phase 2 is free and reproducible with `make up`.
- CI can run a full end-to-end test on every pull request.
- Simulated GPUs cannot show real performance, so all published numbers come from phases 3 and 4.

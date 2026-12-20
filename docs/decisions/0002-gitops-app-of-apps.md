# 0002: GitOps with an Argo CD app of apps

## Status

Accepted, phase 0.

## Context

The platform will grow to a dozen components (Kueue, the GPU operator, vLLM, the gateway, Prometheus and more) across three environments: laptop, a rented VM and GKE. Installing them with ad hoc `kubectl apply` or `helm install` commands drifts quickly and cannot be reviewed.

## Decision

Argo CD is the only thing installed by hand, by `scripts/up.sh`. It then syncs one root Application from `gitops/apps`, and each file there is a child Application for one component. Argo CD also manages its own installation. Versions are pinned (Argo CD v3.6.7).

## Consequences

- Adding a component is a pull request that adds one file under `gitops/apps`.
- The same Git paths will target the GKE cluster in phase 4 with no change to the components.
- Pull requests are tested with `GITOPS_MODE=local`, which applies the manifests directly, because Argo CD can only sync what is already on `main`.

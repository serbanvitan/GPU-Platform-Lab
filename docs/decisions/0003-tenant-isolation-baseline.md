# 0003: Tenant isolation baseline

## Status

Accepted, phase 0.

## Context

Several teams will share one cluster and one pool of GPUs. A noisy or compromised tenant must not starve, read or reach another tenant's workloads.

## Decision

Every tenant is built from the same kustomize base, so isolation is identical and reviewable in one place:

- A namespace with Pod Security Admission at `baseline` (enforced) and `restricted` (warn).
- A ResourceQuota for CPU, memory, pods and load balancers, plus a LimitRange so pods without requests still count against it.
- Network policies that deny all traffic, then allow only traffic inside the tenant's own namespace and DNS.
- A RoleBinding that gives the tenant's group `edit` in its own namespace only.

GPU quotas are deliberately not in the ResourceQuota. Kueue (phase 1) handles GPU admission because it supports borrowing idle quota, preemption and gang admission, which a static quota cannot.

## Consequences

- `make verify` and CI prove isolation with a live cross-tenant connection test.
- The gateway in phase 2 will need an explicit network policy to reach tenant model servers.

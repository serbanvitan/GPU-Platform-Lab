# 0005: Kueue for GPU quotas, sharing and gang admission

## Status

Accepted, phase 1.

## Context

Two tenants share 8 H100 and 4 L4 simulated GPUs. The platform must:

- guarantee each tenant a share of each GPU type,
- let a tenant use GPUs another tenant leaves idle, so expensive hardware is never parked,
- take borrowed GPUs back when their owner needs them,
- start a multi-pod training job only when all of its pods can run, so half-started jobs never hold GPUs they cannot use.

A Kubernetes ResourceQuota (ADR 0003) does none of the last three. It is a hard ceiling per namespace: no borrowing, no preemption, no queue, and it rejects pods instead of making them wait.

## Options considered

| Option | How it works | Why not chosen |
| --- | --- | --- |
| ResourceQuota only | Hard per-namespace limit, enforced at pod creation | No queueing, borrowing, preemption or gang admission |
| Volcano | Replaces the Kubernetes scheduler with its own batch scheduler | Second scheduler to run and debug; more than this platform needs |
| KAI Scheduler (NVIDIA, from Run:ai) | Replaces the scheduler; GPU-aware, fractional GPUs | Strong option, but also a scheduler replacement, and fractional GPUs are not a goal yet |
| **Kueue** | Decides *when* a job may start (admission); the default scheduler still decides *where* | **Chosen** |

## Decision

Use [Kueue](https://kueue.sigs.k8s.io/) 0.21.2, installed by Argo CD:

- **ResourceFlavors** `h100` and `l4` map to node labels, so quota is counted per GPU type and admitted pods are pinned to the right nodes.
- **One ClusterQueue per tenant** with a guaranteed `nominalQuota` (research: 6 H100 + 2 L4; product: 2 H100 + 2 L4).
- **Cohort `gpu-pool`** shared by both queues: idle quota can be borrowed.
- **`reclaimWithinCohort: Any`**: an owner gets its quota back by preempting borrowers.
- **One LocalQueue `gpu` per tenant namespace**: teams submit with one label, `kueue.x-k8s.io/queue-name: gpu`, and never see the ClusterQueues.
- **Gang admission**: Kueue admits a job's pods as one unit, against quota, or not at all. `waitForPodsReady` (on by default since Kueue 0.19) also requeues a job whose admitted pods cannot all become ready.

Kueue is a Kubernetes SIG project, works with the stock scheduler and with plain `batch/v1` Jobs, and is what managed platforms such as GKE recommend for batch and AI workloads.

## Consequences

- `examples/gpu-sharing` shows borrowing and reclaiming; `examples/gang-scheduling` shows all-or-nothing admission.
- Teams must label their jobs; unlabelled jobs bypass Kueue. A later step can make the queue label mandatory with a policy.
- Kueue's API moved to `v1beta2` (the cohort field is `cohortName`), so older examples online need translating.
- Preempted jobs restart from the beginning unless they checkpoint, which phase 4 adds for real training.

# GPU sharing demo: borrowing and reclaiming

## What this shows

Two teams share 8 simulated H100 GPUs. When the product team is idle, research borrows its GPUs so none sit unused; when product needs them, Kueue preempts the borrowed work and gives product its guaranteed quota back.

## Before you start

- The cluster is up: `make up`.
- `make verify` passes.
- Quotas, from `gitops/platform/kueue/cluster-queues.yaml`:

  | Team | H100 | L4 |
  | --- | --- | --- |
  | research | 6 | 2 |
  | product | 2 | 2 |
  | cluster total | 8 | 4 |

  Both ClusterQueues are in the cohort `gpu-pool`, with `reclaimWithinCohort: Any`.

## Run it

From the repository root:

```bash
# 1. Research submits two 4-GPU training jobs: 8 GPUs, 2 more than its quota.
kubectl create -f examples/gpu-sharing/research-job.yaml
kubectl create -f examples/gpu-sharing/research-job.yaml
sleep 10
kubectl get workloads -A              # both research jobs admitted: one is borrowing

# 2. Product submits a 2-GPU serving job that needs H100s.
kubectl create -f examples/gpu-sharing/product-job.yaml
sleep 45

# 3. See who runs where, and why.
kubectl get workloads -A
kubectl get pods -A -o wide | grep -E 'train-|serve-'
kubectl -n tenant-research get events --sort-by=.lastTimestamp | grep -iE 'preempt|evict'
```

Watch it live in a second terminal with `kubectl get workloads -A -w`.

## What you should see

Workloads after product's job arrives: all three are admitted.

```text
NAMESPACE         NAME                    QUEUE   RESERVED IN   ADMITTED   AGE
tenant-product    job-serve-7r5fr-348d6   gpu     product       True       45s
tenant-research   job-train-rkjlr-76c2d   gpu     research      True       56s
tenant-research   job-train-w284h-326bd   gpu     research      True       55s
```

Pods: product and one research job share the H100 node (worker2), and the preempted research job came back on the L4 node (worker3).

```text
tenant-product    serve-7r5fr-c9nnn   1/1   Running   10.244.3.12   gpu-platform-lab-worker2
tenant-research   train-rkjlr-64nvz   1/1   Running   10.244.3.11   gpu-platform-lab-worker2
tenant-research   train-w284h-xd6rj   1/1   Running   10.244.2.11   gpu-platform-lab-worker3
```

Events: Kueue explains the preemption.

```text
Preempted   workload/job-train-w284h-326bd   Preempted to accommodate a workload ... due to
            reclamation within the cohort; preemptor path: /gpu-pool/product;
            preemptee path: /gpu-pool/research
```

## Why it happens

1. **Borrowing.** The first research job takes 4 of research's 6 H100s. The second needs 4 more, but only 2 are left in research's own quota. Product is idle, so Kueue lets research borrow product's 2 H100s from the shared cohort. All 8 H100s are busy and none sit idle.
2. **Reclaiming.** Product submits a job that needs its 2 guaranteed H100s. Because research is over its quota (8 of 6), Kueue preempts one research job (`reclaimWithinCohort: Any`). That job is stopped and goes back to the queue.
3. **Re-admission on another GPU type.** The preempted job goes back to the queue and Kueue tries the next flavor in research's list, `l4`. Research owns 2 L4s and product's 2 L4s are idle, so with borrowing the job fits on 4 L4s. Kueue admits it there and the pod runs on the L4 node (worker3). The job never asked for H100s specifically, so any GPU type was allowed.

The result: guaranteed quota for each team, and full use of the GPUs whenever a team is idle. This is the same model large AI platforms use to share expensive accelerators.

## Clean up

```bash
kubectl delete jobs --all -n tenant-research
kubectl delete jobs --all -n tenant-product
```

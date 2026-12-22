# Gang scheduling demo: all workers or none

## What this shows

Distributed training needs every worker running at the same time. Without Kueue, the scheduler starts the workers that fit and leaves the rest waiting, so GPUs are held by a job that cannot make progress; with Kueue, the job is admitted as one unit or not at all.

## Before you start

- The cluster is up and `make verify` passes.
- No other GPU jobs are running: `kubectl get jobs -A`.

## Run it

Both files describe the same job: 3 workers, 3 H100s each, 9 in total. The cluster has 8 H100s.

```bash
# 1. Without Kueue: watch 2 workers start and 1 wait forever.
kubectl create -f examples/gang-scheduling/without-kueue.yaml
sleep 20
kubectl -n tenant-research get pods -l batch.kubernetes.io/job-name -o wide
kubectl describe node -l gpulab.io/gpu-product=simulated-h100 | grep -A8 "Allocated resources"
kubectl delete jobs --all -n tenant-research

# 2. With Kueue: the whole job waits in the queue and no pod starts.
kubectl create -f examples/gang-scheduling/with-kueue.yaml
sleep 20
kubectl -n tenant-research get workloads
kubectl -n tenant-research get pods
kubectl -n tenant-research describe workloads | grep -A3 -i "message"
```

Then try the happy path: in `with-kueue.yaml`, change `nvidia.com/gpu: 3` to `2` (6 GPUs in total), delete the old job, and create it again. All 3 workers start together.

## What you should see

Paste your real output here after you run it:

- Without Kueue: 2 pods `Running`, 1 pod `Pending` with `Insufficient nvidia.com/gpu`, and 6 of 8 H100s allocated.
- With Kueue: the workload has `ADMITTED` empty, Kueue's message says the quota is insufficient, and no pods exist.

## Why it happens

- The Kubernetes scheduler places **pods one at a time**. It has no idea the 3 pods belong together, so it happily starts 2 of them.
- Kueue looks at the **whole job**. It adds up all 3 pods (9 H100s) and compares that with research's quota plus what it can borrow from the cohort (6 + 2 = 8). It does not fit, so Kueue keeps the job suspended and no pod is created.
- Kueue's `waitForPodsReady` (on by default) adds a second safety net: if an admitted job's pods cannot all become ready, for example because a node failed, Kueue evicts the job and puts it back in the queue instead of letting it hold GPUs forever.

On real hardware this is the difference between 6 H100s, about $15 an hour on demand, burning money for nothing, and the same 6 GPUs staying free for someone else.

## Clean up

```bash
kubectl delete jobs --all -n tenant-research
```

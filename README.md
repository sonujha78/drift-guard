# drift-guard

GitOps on a local `kind` cluster. Git is the only source of truth. Drift is detected and healed by Argo CD, bad releases are rolled back with `git revert`, and a CI gate blocks broken or insecure YAML before merge. Zero cost, fully local.

> Implements RFC-008: Drift Guard.

## Architecture

```mermaid
flowchart LR
    Dev([Developer]) -->|pull request| GH[(GitHub repo)]
    GH -->|PR checks| CI[GitHub Actions<br/>helm lint, kubeconform, conftest]
    CI -->|all green, merge| GH
    GH -->|Argo CD polls every 30s| ARGO[Argo CD<br/>automated sync, prune, self-heal]
    subgraph KIND[kind cluster: dg-cluster]
        ARGO --> DEV[ns dev<br/>1 replica, :23081]
        ARGO --> STG[ns staging<br/>1 replica, :23082]
        ARGO --> PRD[ns prod<br/>2 replicas, :23083]
    end
    Human([Human with kubectl]) -.->|manual change = drift| PRD
    ARGO -.->|detects and reverts| PRD
    REP[drift_report.py] -->|reads Git render and live state| KIND
```

Promotion: dev, then staging, then prod. Each step is a pull request that copies the image tag to the next values file (`scripts/promote.sh`).

## What is in the repo

| Path | Purpose |
|------|---------|
| `app/` | Demo service (Python stdlib): `/healthz`, `/version`, `/`, config value, feature flag. Runs as non-root. |
| `chart/` | One Helm chart for the service. |
| `envs/` | `dev.yaml`, `staging.yaml`, `prod.yaml`: replicas, limits, image tag, feature flag. |
| `argocd/` | Application definitions (automated sync, prune, self-heal) and an AppProject with orphan monitoring. |
| `policy/` | Conftest (Rego) rules enforced in CI. |
| `scripts/` | `up.sh`, `down.sh`, drill scripts, `promote.sh`, `drift_report.py`, `cleanup.sh`. |
| `scenarios/EXPECTED.md` | Expected results, committed before any drill ran. |
| `reports/` | `RESULTS.md` (actual results) and generated drift reports. |
| `docs/RUNBOOK.md` | How to operate, including pausing sync during an incident. |

## Quick start

Needs Ubuntu, Docker, `kind`, `kubectl`, `helm`, Python 3.

```bash
git clone https://github.com/sonujha78/drift-guard.git && cd drift-guard
./scripts/up.sh      # cluster, images, Argo CD, 3 Applications (about 2 min)
./scripts/down.sh    # destroys the whole platform
```

Ports: Argo CD `https://localhost:23080`, dev `23081`, staging `23082`, prod `23083`.
Every script sources `scripts/lib.sh` and refuses to run unless the kube context is `kind-dg-cluster`.

Minimum machine: about 4 GB of free RAM. Argo CD runs without dex and the notifications controller to save memory.

## CI gate

`.github/workflows/ci.yml` runs for dev, staging and prod: `helm lint`, render, `kubeconform` (schema), then `conftest` (policy). Branch protection on `main` requires a pull request and all three checks, with no bypass.

Policy rules: no root, CPU and memory limits on every container, no `latest` tag, readiness and liveness probes, at least 2 replicas in prod, no plain Secret data in Git.

## Results

Expected results were written first (`scenarios/EXPECTED.md`), then each drill was run. Full details are in `reports/RESULTS.md`.

| # | Drill | Result |
|---|-------|--------|
| 1 | `kubectl scale` prod by hand | Restored by self-heal in **1.2 s** (OutOfSync seen in Argo CD events) |
| 2 | Edit ConfigMap in dev | Reverted in **1.2 s**, new pod serves the Git value |
| 3 | New image tag in dev values only | Dev updated **44.9 s** after push, staging and prod stayed on the old tag |
| 4 | Broken readiness probe | Rollout stalled, old pod kept serving, health **Degraded** about 90 s after push |
| 5 | `git revert` of the bad release | Healthy again **30.1 s** after the revert push |
| 6 | PR with `image: latest` | CI failed: `RULE no-latest-tag`, merge button disabled |
| 7 | PR with invalid YAML | CI failed at the **kubeconform** step, policy step skipped |
| 8 | Resource deleted from Git | Pruned **28.3 s** after push |
| 9 | Extra Deployment made by hand in prod | Reported as orphaned, **not** deleted (see bugs) |
| 10 | Git unreachable for 90 s | Prod pods unchanged, recovered by itself in **30.0 s** |

Also proven: promotion dev, staging, prod through PRs #5 and #6; drift report catches drift (exit code 1) and is clean after heal (exit code 0); full destroy and rebuild with two commands in **126 s**; the safety guard refuses a wrong kube context.

## Design decisions

- **Helm, not Kustomize.** Per-environment values files are easy to diff, and one chart covers all three environments. Kustomize overlays would work too.
- **One repository for app and manifests.** Simple for a demo. In production I would use two repositories, so an app commit cannot change what is deployed by itself and so access can be separated.
- **No registry.** Images are built locally and loaded with `kind load docker-image`.
- **Conftest for policy.** A single small binary, easy to run in CI. The Kyverno CLI was not tried.
- **Secrets.** The demo creates no Secrets at all, and the CI rule `no-plain-secret` blocks a Secret with data in Git. This is safe enough for a demo because there is nothing to leak. In production I would use Sealed Secrets, SOPS with age, or an external secret manager.

## Bugs and surprises found while building

1. **Drill 1 poll missed OutOfSync.** My 0.5 s poll reported `seen_OutOfSync=no` because self-heal was faster. Argo CD events were used as proof instead.
2. **My drill 9 expectation was wrong.** Argo CD prunes only resources it tracks, so a hand-made Deployment is not deleted. The expectation was corrected and committed before running the drill. With orphan monitoring on, Argo CD reports it.
3. **Stale curl in drill 3.** One request still hit the old pod during the rolling update. A re-check showed one pod, all requests on the new tag.
4. **Broken rollout took too long to show Degraded.** The default is about 10 minutes, so `progressDeadlineSeconds: 60` was added to the chart.
5. **The gate did not block at first.** CI showed red but the merge button was still enabled. Branch protection with required checks and no bypass fixed it.
6. **Required approvals blocked a solo developer.** Fixed by requiring a PR and status checks, without approvals.
7. **Drift reporter crashed.** `kubectl --dry-run -o json` printed several JSON objects, not one List. The parser was fixed to read a stream of objects.

## Limitations

- The 30 s reconciliation interval used for the drills was set by hand on `argocd-cm`, so a fresh `up.sh` uses the Argo CD default of about 3 minutes.
- Images are built locally, not in CI.
- `drill-03`, `drill-05` and `drill-08` push straight to `main`. They were run before branch protection was turned on, and need protection relaxed to run again.
- Stretch goals (ApplicationSet per PR, Argo Rollouts, notifications, Prometheus) were not built.

## Cleanup

`./scripts/cleanup.sh` removes the `dg-cluster` cluster, the `dg-app` images, temp files and the kube context. It touches nothing else.

## License

MIT

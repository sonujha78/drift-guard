# Expected results (written BEFORE running any drill)

Committed before the drills so results cannot be bent to fit.
Actual results go in reports/RESULTS.md after each drill.

| # | Drill | Expected result |
|---|-------|-----------------|
| 1 | `kubectl scale` prod deployment by hand | Argo CD shows OutOfSync, then self-heal restores replicas from Git. Drift time is recorded. |
| 2 | Edit ConfigMap in cluster | Change is reverted, pods pick up the Git value. |
| 3 | New image tag merged to dev values | Dev updates by itself. Staging and prod stay on old tag. |
| 4 | Release with broken readiness probe | Rollout stops, old pods keep serving, health = Degraded. |
| 5 | `git revert` of the bad release | Cluster returns to last good version. Time from revert to Healthy is measured. |
| 6 | PR with `image: app:latest` | CI fails and names the violated rule. |
| 7 | PR with invalid YAML | CI fails at the schema step, before any cluster is involved. |
| 8 | Resource deleted from Git | Prune removes it from the cluster. |
| 9 | Extra Deployment created by hand in prod | Detected as unmanaged and reported (removed if prune applies). |
| 10 | Git repo unreachable for a few minutes | Running workloads untouched. Argo CD recovers by itself afterwards. |

## Refinement for drill 9 (written before running it)
Argo CD prunes only resources it tracks, so a hand-made Deployment in prod is NOT deleted.
With orphan monitoring on (AppProject `orphanedResources.warn: true`), dg-prod shows an
OrphanedResourceWarning naming the rogue Deployment. The Deployment keeps running until a human removes it.

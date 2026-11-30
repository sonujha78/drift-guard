# Drill results (actual)

## Drill 1: manual `kubectl scale` on prod
- Expected: OutOfSync, then restored from Git, drift time recorded.
- Actual: prod scaled 2 -> 5 by hand, restored to 2 in **1.2 s** by self-heal. PASS.
- Proof: Argo CD events show `Synced -> OutOfSync`, `Initiated automated sync`, `OutOfSync -> Synced` within the same second.
- Note: my polling script reported `seen_OutOfSync=no` because heal finished faster than the 0.5 s poll. Argo CD events are the ground truth, not the poll.

## Drill 2: manual ConfigMap edit in dev
- Expected: change reverted, pods pick up the Git value.
- Actual: GREETING patched to "HACKED BY HAND", reverted to Git value in **1.2 s**. A freshly restarted pod serves the Git value. PASS.

## Drill 9: extra Deployment created by hand in prod
- Expected (refined before the drill): reported as orphaned, NOT pruned.
- Actual: `dg-rogue` Deployment created in prod. Argo CD raised `Application has 3 orphaned resources` (AppProject `orphanedResources.warn: true`). The Deployment kept running (1/1) until I deleted it by hand. PASS.
- Lesson: prune only removes resources Argo CD tracks. Unmanaged resources need orphan monitoring plus a human (or a separate cleanup job).

## Drill 8: resource deleted from Git
- Expected: prune removes it from the cluster.
- Actual: ConfigMap `dg-extra` added via Git (appeared in dev), then removed from Git. Pruned from the cluster **28.3 s** after the push. PASS.
- Note: Argo CD reconciliation interval was lowered to 30 s (`timeout.reconciliation`) for the drills, so this time reflects polling, not a webhook. Default is about 3 min.

## Drill 3: new image tag merged to dev values
- Expected: dev updates by itself, staging and prod stay on the old tag.
- Actual: tag `1.1.0` merged to `envs/dev.yaml` only. Dev served `1.1.0` **44.9 s** after the push (30 s polling plus rollout). Staging and prod stayed on `2767a9e`. PASS.
- Note: right after the first poll hit `1.1.0`, one more curl still returned the old version because the old pod was still terminating during the rolling update. A re-check showed one pod, image `1.1.0`, all requests `1.1.0`.

## Drill 4: release with a broken readiness probe (dev)
- Expected: rollout stops, old pods keep serving, health = Degraded.
- Actual: bad commit `f57d6b3` (readiness path `/broken`) merged. New pod stayed `0/1`, old pod stayed `1/1` and kept serving `1.1.0`. Argo CD health went Healthy -> Progressing -> **Degraded about 90 s after the push** (30 s polling plus `progressDeadlineSeconds: 60`). PASS.
- Note: chart was changed first (separate good commit) to make the readiness path a value and set `progressDeadlineSeconds: 60`, otherwise Degraded takes about 10 min.

## Drill 5: rollback with `git revert`
- Expected: cluster returns to last good version, time from revert to Healthy measured.
- Actual: `git revert f57d6b3` pushed as `79894fa`. dg-dev went from Degraded to Synced + Healthy **30.1 s** after the push. Bad pod removed, dev kept serving `1.1.0` the whole time. PASS.
- Note: recovery is fast because the old pod was never removed (the bad rollout had stalled), and most of the 30 s is the polling interval. A webhook would cut it further.
- Rollback is a reviewed, auditable Git commit, not commands typed from memory.

## Drill 6: PR with `image: app:latest`
- Expected: CI fails and names the violated rule.
- Actual: PR #1 set dev tag to `latest`. `validate (dev)` failed at the conftest step: `RULE no-latest-tag: container 'app' uses image 'dg-app:latest'` (27 tests, 26 passed, 1 failure). Staging and prod checks stayed green. PASS.
- Gate enforcement: branch protection on `main` requires PR plus `validate (dev|staging|prod)`, with no bypass. The Merge button was disabled for PR #1.

## Drill 7: PR with invalid YAML
- Expected: CI fails at the schema step, before any cluster is involved.
- Actual: PR #3 set `replicaCount: "two"` in dev values. Helm lint and render passed (valid YAML), then `Schema check (kubeconform)` failed: `'/spec/replicas' ... expected integer or null, but got string` (3 resources, 2 valid, 1 invalid). Policy check was skipped. Staging and prod stayed green. PASS.
- Note: plain YAML syntax errors are caught even earlier, by `helm lint`. I used a type error to prove the schema step specifically.

## Promotion flow: dev -> staging -> prod (M6)
- Expected: a change reaches prod only after dev and staging, each step a pull request.
- Actual: tag `1.1.0` was in dev (drill 3). PR #5 promoted it to staging, PR #6 promoted it to prod (`scripts/promote.sh`). Each PR passed the required `validate` checks (prod also runs the `prod-replicas` policy) before merge. After PR #5, staging served `1.1.0` while prod stayed on `2767a9e`. After PR #6, all three envs served `1.1.0`, prod ran 2 pods, all apps Synced and Healthy. PASS.
- Enforced by branch protection: no direct push to `main`, merge blocked until all checks are green, no bypass.

## Drill 10: Git repository unreachable
- Expected: running workloads untouched, controller recovers by itself afterwards.
- Actual: Git was made unreachable for Argo CD's repo-server (`github.com` pointed to 127.0.0.1). Argo CD raised `failed to list refs ... dial` on dg-prod. After 90 s of outage the prod pod list was **identical** and prod kept serving `1.1.0`. After access was restored the error cleared on its own and dg-prod was Synced + Healthy **30.0 s** after the repo-server rollout finished. PASS.
- Note: the recovery time includes the repo-server restart and the 30 s polling interval.
- Lesson: a Git outage stops new deployments, not running workloads.

## Drift reporter and sync pause (M8, risk "self-heal fights a human")
- Expected: a report built from real cluster state shows drift, with names and field names only. Pausing sync for an application works.
- Actual: auto-sync on dg-prod was paused (`syncPolicy.automated: null`), prod was scaled to 3 by hand and a rogue Deployment was added. `scripts/drift_report.py` showed prod `OutOfSync`, 1 drifted resource (`Deployment/dg-app`, field `spec.replicas`) and 1 unmanaged (`Deployment/dg-rogue`), exit code 1. After auto-sync was restored, replicas went back to 2 and the next report was clean (exit 0). PASS.
- Reports: `reports/drift-report-with-drift.md|json` (during drift) and `reports/drift-report.md|json` (clean).
- Reports contain resource names, counts and field names only, no values.

## One command up, one command down (Definition of Done)
- Expected: one command creates and one command destroys the whole local platform.
- Actual: `scripts/down.sh` deleted `dg-cluster`. `scripts/up.sh` then rebuilt everything (cluster, images, Argo CD, 3 Applications) in **126 s**. All three apps Synced + Healthy, dev, staging and prod all served `1.1.0`, with no `kubectl apply` of the workloads (Git did that). PASS.

## Safety guard and secret scan (Definition of Done)
- Expected: no script can touch a cluster other than `kind-dg-cluster`. No secret value in Git or in any report.
- Actual (guard): with kube context `fake-prod` active, `scripts/apps-apply.sh` stopped with `REFUSED: current kube context is 'fake-prod', expected 'kind-dg-cluster'` and exit code 1. Every script sources `scripts/lib.sh`, which runs this check. PASS.
- Actual (secrets): `git grep` for password, api key, private key, token and similar patterns over tracked files found nothing. The demo uses no Secret objects at all, and the CI policy `no-plain-secret` would block one that carries data. PASS.

# Runbook

## Start and stop
- Start everything: `./scripts/up.sh`
- Destroy everything: `./scripts/down.sh`
- Remove all project leftovers (cluster, images, temp files): `./scripts/cleanup.sh`

## Check state
```bash
kubectl -n argocd get applications
python3 scripts/drift_report.py     # exit code 0 = no drift, 1 = drift found
```
Reports: `reports/drift-report.md` and `.json` (names, counts, field names only).

## Pause self-heal during an incident
Self-heal reverts hand edits within seconds. If you must change something by hand during an incident, pause automated sync for that application first:
```bash
kubectl -n argocd patch app dg-prod --type merge -p '{"spec":{"syncPolicy":{"automated":null}}}'
```
Resume afterwards (this also reverts anything still different from Git):
```bash
kubectl -n argocd patch app dg-prod --type merge -p '{"spec":{"syncPolicy":{"automated":{"prune":true,"selfHeal":true}}}}'
```
Then put the real fix into Git through a pull request.

## Roll back a bad release
```bash
git revert <bad-commit>     # then open a PR and merge it
```
Argo CD returns the cluster to the last good version. Measured recovery: about 30 s.

## Promote a release
```bash
git checkout -b promote-staging && ./scripts/promote.sh dev staging     # open PR, merge
git checkout main && git pull && git checkout -b promote-prod && ./scripts/promote.sh staging prod   # open PR, merge
```

## If Argo CD cannot reach Git
Running workloads are not touched. Fix the network or the repo access, and Argo CD recovers by itself.

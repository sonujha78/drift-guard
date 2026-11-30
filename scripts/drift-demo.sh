#!/usr/bin/env bash
# Pause auto-sync on prod, create drift, prove the reporter sees it, resume sync, prove heal.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
dg_guard
echo "--- 1. pause auto-sync on dg-prod (incident mode)"
kubectl -n argocd patch app dg-prod --type merge -p '{"spec":{"syncPolicy":{"automated":null}}}'
echo "--- 2. create drift: scale to 3 and add a rogue deployment"
kubectl -n prod scale deploy dg-app --replicas=3
kubectl -n prod create deployment dg-rogue --image=dg-app:1.1.0
sleep 5
echo "--- 3. run reporter (exit code 1 expected)"
python3 drift_report.py || echo "reporter exit code: $?"
cp ../reports/drift-report.md ../reports/drift-report-with-drift.md
cp ../reports/drift-report.json ../reports/drift-report-with-drift.json
echo "--- 4. resume auto-sync"
kubectl -n argocd patch app dg-prod --type merge -p '{"spec":{"syncPolicy":{"automated":{"prune":true,"selfHeal":true}}}}'
for i in $(seq 1 30); do
  [ "$(kubectl -n prod get deploy dg-app -o jsonpath='{.spec.replicas}')" = "2" ] && break
  sleep 1
done
echo "prod replicas after resume: $(kubectl -n prod get deploy dg-app -o jsonpath='{.spec.replicas}')"
kubectl -n prod delete deploy dg-rogue
sleep 5
echo "--- 5. clean report"
python3 drift_report.py; echo "reporter exit code: $?"

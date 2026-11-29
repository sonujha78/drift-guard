#!/usr/bin/env bash
# Drill 9: create an extra Deployment by hand in prod, see how Argo CD reacts.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
dg_guard
kubectl apply -f ../argocd/appproject-default.yaml
kubectl -n prod create deployment dg-rogue --image=dg-app:2767a9e
for i in $(seq 1 45); do
  msg=$(kubectl -n argocd get app dg-prod -o jsonpath='{.status.conditions[?(@.type=="OrphanedResourceWarning")].message}')
  [ -n "$msg" ] && break
  sleep 2
done
echo "Argo CD warning: ${msg:-NONE}"
sleep 20
kubectl -n prod get deploy

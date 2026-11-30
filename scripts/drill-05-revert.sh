#!/usr/bin/env bash
# Drill 5: git revert the bad release, measure time from push to Healthy.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
dg_guard
BAD=${1:-f57d6b3}
now() { date +%s.%N; }
echo "before: health=$(kubectl -n argocd get app dg-dev -o jsonpath='{.status.health.status}')"
git revert --no-edit "$BAD"
NEW=$(git rev-parse HEAD)
git push -q origin main
t0=$(now)
for i in $(seq 1 300); do
  rev=$(kubectl -n argocd get app dg-dev -o jsonpath='{.status.sync.revision}')
  sync=$(kubectl -n argocd get app dg-dev -o jsonpath='{.status.sync.status}')
  h=$(kubectl -n argocd get app dg-dev -o jsonpath='{.status.health.status}')
  if [ "$rev" = "$NEW" ] && [ "$sync" = "Synced" ] && [ "$h" = "Healthy" ]; then break; fi
  sleep 1
done
t1=$(now)
el=$(echo "$t1 - $t0" | bc -l)
printf "RESULT drill=5 revert_commit=%s health=%s recovery_seconds=%.1f\n" "${NEW:0:7}" "$h" "$el"
kubectl -n dev get pods
echo "dev serving: $(curl -s localhost:23081/version)"

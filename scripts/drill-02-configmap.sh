#!/usr/bin/env bash
# Drill 2: edit ConfigMap by hand in dev, measure time until Argo CD reverts it.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
dg_guard
now() { date +%s.%N; }
want=$(kubectl -n dev get cm dg-app-config -o jsonpath='{.data.GREETING}')
echo "Git value: $want"
t0=$(now)
kubectl -n dev patch cm dg-app-config --type merge -p '{"data":{"GREETING":"HACKED BY HAND"}}'
while true; do
  cur=$(kubectl -n dev get cm dg-app-config -o jsonpath='{.data.GREETING}')
  [ "$cur" = "$want" ] && break
  sleep 0.2
done
t1=$(now)
el=$(echo "$t1 - $t0" | bc -l)
printf "RESULT drill=2 configmap_reverted=yes revert_seconds=%.1f\n" "$el"
kubectl -n dev delete pod -l app=dg-app --wait=true >/dev/null
kubectl -n dev rollout status deploy/dg-app --timeout=60s >/dev/null
sleep 2
echo "New pod serves: $(curl -s localhost:23081/)"

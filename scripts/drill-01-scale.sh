#!/usr/bin/env bash
# Drill 1: scale prod by hand, measure time until Argo CD restores the Git value.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
dg_guard
now() { date +%s.%N; }
want=$(kubectl -n prod get deploy dg-app -o jsonpath='{.spec.replicas}')
echo "Git/desired replicas: $want"
t0=$(now)
kubectl -n prod scale deploy dg-app --replicas=5
echo "Manual scale to 5 done at t0"
seen_out=no
while true; do
  cur=$(kubectl -n prod get deploy dg-app -o jsonpath='{.spec.replicas}')
  st=$(kubectl -n argocd get app dg-prod -o jsonpath='{.status.sync.status}')
  [ "$st" = "OutOfSync" ] && seen_out=yes
  [ "$cur" = "$want" ] && break
  sleep 0.5
done
t1=$(now)
el=$(echo "$t1 - $t0" | bc -l)
printf "RESULT drill=1 restored_replicas=%s seen_OutOfSync=%s heal_seconds=%.1f\n" "$want" "$seen_out" "$el"

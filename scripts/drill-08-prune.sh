#!/usr/bin/env bash
# Drill 8: add a ConfigMap via Git, then delete it from Git. Measure prune time.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
dg_guard
now() { date +%s.%N; }
F=../chart/templates/extra-configmap.yaml
cat > $F <<'YAML'
apiVersion: v1
kind: ConfigMap
metadata:
  name: dg-extra
data:
  purpose: "prune drill"
YAML
git add $F && git commit -qm "drill 8: add dg-extra ConfigMap" && git push -q origin main
for i in $(seq 1 150); do
  kubectl -n dev get cm dg-extra >/dev/null 2>&1 && break
  sleep 2
done
kubectl -n dev get cm dg-extra
git rm -q $F && git commit -qm "drill 8: remove dg-extra ConfigMap from Git" && git push -q origin main
t0=$(now)
for i in $(seq 1 150); do
  kubectl -n dev get cm dg-extra >/dev/null 2>&1 || break
  sleep 1
done
t1=$(now)
el=$(echo "$t1 - $t0" | bc -l)
if kubectl -n dev get cm dg-extra >/dev/null 2>&1; then
  echo "RESULT drill=8 pruned=NO"
else
  printf "RESULT drill=8 pruned=yes prune_seconds_after_push=%.1f\n" "$el"
fi

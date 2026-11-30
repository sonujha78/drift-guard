#!/usr/bin/env bash
# Drill 10: make Git unreachable for Argo CD, check workloads stay untouched, check self-recovery.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
dg_guard
now() { date +%s.%N; }
cond() { kubectl -n argocd get app dg-prod -o jsonpath='{.status.conditions[?(@.type=="ComparisonError")].message}'; }
kubectl -n prod get pods -o name | sort > /tmp/dg-pods-before
echo "prod before: $(curl -s localhost:23083/version)"

echo "--- cutting Git access (repo-server: github.com -> 127.0.0.1)"
kubectl -n argocd patch deploy argocd-repo-server --type merge \
  -p '{"spec":{"template":{"spec":{"hostAliases":[{"ip":"127.0.0.1","hostnames":["github.com"]}]}}}}'
kubectl -n argocd rollout status deploy/argocd-repo-server --timeout=120s
kubectl -n argocd annotate app dg-prod argocd.argoproj.io/refresh=hard --overwrite >/dev/null
for i in $(seq 1 45); do [ -n "$(cond)" ] && break; sleep 2; done
echo "Argo CD error: $(cond | head -c 220)"
echo "--- Git stays down for 90 s"
sleep 90
kubectl -n prod get pods -o name | sort > /tmp/dg-pods-after
if diff -q /tmp/dg-pods-before /tmp/dg-pods-after >/dev/null; then echo "prod pods unchanged: YES"; else echo "prod pods unchanged: NO"; fi
echo "prod during outage: $(curl -s localhost:23083/version)"

echo "--- restoring Git access"
kubectl -n argocd patch deploy argocd-repo-server --type json \
  -p '[{"op":"remove","path":"/spec/template/spec/hostAliases"}]'
t0=$(now)
kubectl -n argocd rollout status deploy/argocd-repo-server --timeout=120s
for i in $(seq 1 120); do
  s=$(kubectl -n argocd get app dg-prod -o jsonpath='{.status.sync.status}')
  h=$(kubectl -n argocd get app dg-prod -o jsonpath='{.status.health.status}')
  if [ -z "$(cond)" ] && [ "$s" = "Synced" ] && [ "$h" = "Healthy" ]; then break; fi
  sleep 2
done
t1=$(now)
el=$(echo "$t1 - $t0" | bc -l)
printf "RESULT drill=10 error_cleared=%s sync=%s health=%s recovery_seconds_after_restore=%.1f\n" "$([ -z "$(cond)" ] && echo yes || echo no)" "$s" "$h" "$el"

#!/usr/bin/env bash
# Drill 4: merge a release with a broken readiness probe into dev.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
dg_guard
echo 'readinessPath: /broken' >> ../envs/dev.yaml
git add ../envs/dev.yaml
git commit -qm "BAD RELEASE: dev readiness probe points to /broken"
git rev-parse --short HEAD > /tmp/dg-bad-commit
echo "bad commit: $(cat /tmp/dg-bad-commit)"
git push -q origin main
for i in $(seq 1 60); do
  h=$(kubectl -n argocd get app dg-dev -o jsonpath='{.status.health.status}')
  echo "t=$((i*5))s health=$h"
  [ "$h" = "Degraded" ] && break
  sleep 5
done
kubectl -n dev get pods
echo "dev still serving: $(curl -s localhost:23081/version)"

#!/usr/bin/env bash
# One command: cluster + images + Argo CD + the 3 Applications. Git does the rest.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
START=$(date +%s)
./cluster-up.sh
for tag in $(grep -ohP 'tag: "\K[^"]+' ../envs/*.yaml | sort -u); do
  docker image inspect "dg-app:$tag" >/dev/null 2>&1 || docker build -t "dg-app:$tag" ../app
  kind load docker-image "dg-app:$tag" --name "$DG_CLUSTER"
done
./argocd-install.sh
./apps-apply.sh
for i in $(seq 1 90); do
  ok=$(kubectl -n argocd get applications --no-headers 2>/dev/null | grep -c "Synced *Healthy" || true)
  [ "$ok" = "3" ] && break
  sleep 3
done
kubectl -n argocd get applications
for p in 23081 23082 23083; do curl -s localhost:$p/version; echo; done
echo "platform up in $(( $(date +%s) - START )) s"

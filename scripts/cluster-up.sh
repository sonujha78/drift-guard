#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
if kind get clusters | grep -qx "$DG_CLUSTER"; then
  echo "dg-cluster already exists"
else
  kind create cluster --name "$DG_CLUSTER" --config kind-config.yaml
fi
kubectl config use-context "$DG_CONTEXT" >/dev/null
dg_guard
for ns in dev staging prod; do
  kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
done
kubectl get nodes
kubectl get ns dev staging prod

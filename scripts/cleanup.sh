#!/usr/bin/env bash
# Removes everything this project created on the machine, and nothing else:
# the dg-cluster kind cluster, the dg-app images, temp files, and the kube context.
set -euo pipefail
kind delete cluster --name dg-cluster || true
docker images --format '{{.Repository}}:{{.Tag}}' | grep '^dg-app:' | xargs -r docker rmi -f
docker rm -f dg-test 2>/dev/null || true
rm -f /tmp/dg-pods-before /tmp/dg-pods-after /tmp/dg-bad-commit /tmp/rendered.yaml
kubectl config delete-context kind-dg-cluster 2>/dev/null || true
echo "drift-guard cleanup done (repo folder is left for you to delete)"

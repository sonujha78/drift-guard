#!/usr/bin/env bash
# One-time bootstrap: hand the 3 Applications to Argo CD. After this, Git drives everything.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
dg_guard
kubectl apply -f ../argocd/

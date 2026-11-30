#!/usr/bin/env bash
# One command: destroy the whole local platform (only the dg-cluster kind cluster).
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
kind delete cluster --name "$DG_CLUSTER"
echo "platform destroyed"

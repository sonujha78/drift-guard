#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
kind delete cluster --name "$DG_CLUSTER"

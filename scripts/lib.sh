#!/usr/bin/env bash
# Safety guard: every script sources this and refuses to touch any other cluster.
set -euo pipefail
DG_CLUSTER="dg-cluster"
DG_CONTEXT="kind-dg-cluster"
dg_guard() {
  local ctx
  ctx="$(kubectl config current-context 2>/dev/null || true)"
  if [ "$ctx" != "$DG_CONTEXT" ]; then
    echo "REFUSED: current kube context is '$ctx', expected '$DG_CONTEXT'" >&2
    exit 1
  fi
}

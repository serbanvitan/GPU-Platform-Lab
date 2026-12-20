#!/usr/bin/env bash
# Delete the local cluster and everything in it.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"
need kind
if cluster_exists; then
  kind delete cluster --name "$CLUSTER_NAME"
  ok "cluster '$CLUSTER_NAME' deleted"
else
  ok "no cluster '$CLUSTER_NAME' to delete"
fi

#!/usr/bin/env bash
# Open the Argo CD dashboard on http://localhost:8080.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"
need kubectl
password="$(kctx -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"
log "Argo CD: http://localhost:8080  user: admin  password: $password"
log "press Ctrl+C to stop"
kctx -n argocd port-forward svc/argocd-server 8080:80

#!/usr/bin/env bash
# Static checks that need no cluster: YAML lint, render every kustomization,
# and validate the output against Kubernetes schemas.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"
need kubectl; need kubeconform; need yamllint

cd "$REPO_ROOT"
log "yamllint"
yamllint -s .
ok "YAML is clean"

log "kustomize build + kubeconform"
schemas='https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
for dir in gitops/platform/system gitops/platform/kueue gitops/platform/tenants; do
  kubectl kustomize "$dir" | kubeconform -strict -summary -schema-location default -schema-location "$schemas"
done
kubeconform -strict -summary -schema-location default -schema-location "$schemas" gitops/apps gitops/bootstrap/root-app.yaml
ok "manifests are valid"

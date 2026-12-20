# GPU Platform Lab: run `make help` for the list of targets.
SHELL := /usr/bin/env bash
.DEFAULT_GOAL := help

.PHONY: help doctor up up-local verify argocd-ui validate down

help: ## Show this help
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

doctor: ## Check that Docker, kind and kubectl are ready
	@scripts/doctor.sh

up: ## Create the cluster and let Argo CD sync the platform from GitHub
	@scripts/up.sh

up-local: ## Create the cluster and apply manifests from this checkout (no push needed)
	@GITOPS_MODE=local scripts/up.sh

verify: ## Check nodes, GitOps sync and tenant isolation
	@scripts/verify.sh

argocd-ui: ## Open the Argo CD dashboard on http://localhost:8080
	@scripts/argocd-ui.sh

validate: ## Lint YAML and validate manifests against Kubernetes schemas
	@scripts/validate.sh

down: ## Delete the local cluster
	@scripts/down.sh

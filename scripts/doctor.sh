#!/usr/bin/env bash
# Check that the tools the lab needs are installed and Docker has enough memory.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

missing=0
check() {
  local bin="$1" hint="$2"
  if command -v "$bin" >/dev/null 2>&1; then
    ok "$bin found"
  else
    warn "$bin missing: $hint"
    missing=1
  fi
}

check docker  "install Docker Desktop (Windows/macOS) or Docker Engine (Linux)"
check kind    "https://kind.sigs.k8s.io/docs/user/quick-start/#installation"
check kubectl "https://kubernetes.io/docs/tasks/tools/"
check make    "sudo apt install make (inside WSL on Windows)"

if command -v docker >/dev/null 2>&1; then
  if docker info >/dev/null 2>&1; then
    ok "Docker daemon is running"
    mem_bytes="$(docker info --format '{{.MemTotal}}' 2>/dev/null || echo 0)"
    mem_gb=$((mem_bytes / 1024 / 1024 / 1024))
    if [ "$mem_gb" -lt 6 ]; then
      warn "Docker has ${mem_gb} GiB of memory; give it at least 6 GiB (8+ recommended)"
    else
      ok "Docker has ${mem_gb} GiB of memory"
    fi
  else
    warn "Docker is installed but not running (on Windows: start Docker Desktop and enable WSL integration)"
    missing=1
  fi
fi

if [ "$missing" -eq 0 ]; then
  ok "ready: run 'make up'"
else
  die "fix the items above, then run 'make doctor' again"
fi

#!/usr/bin/env bash
# Verify (and optionally install) required tools.
# Usage: 00_prereqs.sh [--install]
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

install=0
[[ "${1:-}" == "--install" ]] && install=1

missing=()
for cmd in podman duckdb curl; do
  command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
done

if ((${#missing[@]})); then
  if ((install)); then
    require_cmd pacman
    pkgs=(podman duckdb)
    for m in "${missing[@]}"; do
      [[ "$m" == "curl" ]] && pkgs+=(curl)
    done
    log "Installing: ${pkgs[*]}"
    sudo pacman -S --needed "${pkgs[@]}"
  else
    msg="Missing: ${missing[*]}. Run 'make prereqs' (installs via pacman)."
    if [[ " ${missing[*]} " != *" curl "* ]]; then
      die "$msg"
    else
      die "$msg"
    fi
  fi
fi

# Re-check after install.
for cmd in podman duckdb curl; do
  require_cmd "$cmd"
done

log "podman: $(podman --version)"
log "duckdb: $(duckdb --version)"
log "All prerequisites present."

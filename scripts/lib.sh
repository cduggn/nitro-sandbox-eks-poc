#!/usr/bin/env bash
# Sourced by every script: loads config.env and shared helpers.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/config.env"

export AWS_PAGER=""
export AWS_REGION="$REGION"
STATE_DIR="$ROOT/.state"
CACHE_DIR="$ROOT/.cache"
mkdir -p "$STATE_DIR" "$CACHE_DIR"

die() { echo "ERROR: $*" >&2; exit 1; }

need() {
  local tool
  for tool in "$@"; do
    command -v "$tool" >/dev/null 2>&1 || die "$tool is not installed (see README, Tools)"
  done
}

confirm() {
  local answer
  read -r -p "$1 [type yes] " answer
  [ "$answer" = "yes" ] || die "aborted"
}

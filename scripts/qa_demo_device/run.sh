#!/usr/bin/env bash
# Demo Device dedicated to this fork's QA, against the EzKey community instance (docs/ezkey/community-qa.md).
# Usage: run.sh [up|down|logs|ps]
#   EZKEY_REF   EzKey commit to build: the one the community instance runs
#   EZKEY_REPO  local clone of mgagp/ezkey (default: ~/github/ezkey)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
export EZKEY_REF="${EZKEY_REF:-30268c87}"
export EZKEY_SRC="$HOME/.cache/openauthenticator-lab/ezkey-$EZKEY_REF"
if [ ! -d "$EZKEY_SRC" ]; then
  mkdir -p "$EZKEY_SRC"
  git -C "${EZKEY_REPO:-$HOME/github/ezkey}" archive "$EZKEY_REF" | tar -x -C "$EZKEY_SRC"
fi
cmd="${1:-up}"
if [ "$cmd" = up ]; then set -- up -d --build; else set -- "$cmd" "${@:2}"; fi
exec docker compose -f "$here/compose.yml" "$@"

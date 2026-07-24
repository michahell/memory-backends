#!/usr/bin/env bash
# Stop HindSight and TinySearch. LM Studio is left running on purpose.

set -uo pipefail

FAIL=0

# ── HindSight ───────────────────────────────────────────────────────
if docker inspect hindsight >/dev/null 2>&1; then
  if [ "$(docker inspect -f '{{.State.Running}}' hindsight 2>/dev/null)" = "true" ]; then
    if docker stop hindsight >/dev/null; then
      printf "✓ HindSight: stopped\n"
    else
      printf "✗ HindSight: failed to stop\n"
      FAIL=1
    fi
  else
    printf "✓ HindSight: already stopped\n"
  fi
else
  printf "✓ HindSight: no container found\n"
fi

# ── TinySearch ──────────────────────────────────────────────────────
# tinysearch.sh runs its container with --rm and no --name, so find it
# by image instead.
TINYSEARCH_IDS=$(docker ps -q --filter "ancestor=marcellm01/tinysearch:latest")

if [ -n "$TINYSEARCH_IDS" ]; then
  if docker stop $TINYSEARCH_IDS >/dev/null; then
    printf "✓ TinySearch: stopped\n"
  else
    printf "✗ TinySearch: failed to stop\n"
    FAIL=1
  fi
else
  printf "✓ TinySearch: already stopped\n"
fi

printf "\nLM Studio was left running.\n"

exit $FAIL

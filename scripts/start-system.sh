#!/usr/bin/env bash
# Verify all stock analysis services are healthy. Any service that
# isn't running is started using the other scripts in this directory,
# then re-checked until it comes up (or a timeout is hit).
# Exits 0 if all services end up healthy, 1 if any fail to start.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
LOG_DIR="$PROJECT_ROOT/hindsight-logs"
mkdir -p "$LOG_DIR"

WAIT_TIMEOUT=60   # seconds to wait for a service to come up after starting it
WAIT_INTERVAL=2

FAIL=0

# ── helpers ──────────────────────────────────────────────────────────

wait_for() {
  # wait_for <description> <check-function>
  local desc="$1" check_fn="$2"
  local waited=0
  printf "  waiting for %s to come up" "$desc"
  while ! "$check_fn"; do
    if [ "$waited" -ge "$WAIT_TIMEOUT" ]; then
      printf "\n  ✗ %s did not come up within %ss\n" "$desc" "$WAIT_TIMEOUT"
      return 1
    fi
    printf "."
    sleep "$WAIT_INTERVAL"
    waited=$((waited + WAIT_INTERVAL))
  done
  printf "\n"
  return 0
}

# ── LM Studio ──────────────────────────────────────────────────────
lm_studio_up() {
  lms ls 2>/dev/null | grep -q "✓ LOADED"
}

check_lm_studio() {
  if lm_studio_up; then
    MODEL=$(lms ls 2>/dev/null | grep "✓ LOADED" | head -1 | awk '{print $1}')
    printf "✓ LM Studio: running (model: %s)\n" "$MODEL"
    return 0
  fi

  printf "✗ LM Studio: not running or no model loaded — starting it...\n"
  nohup bash "$SCRIPT_DIR/lm-studio.sh" > "$LOG_DIR/lm-studio.log" 2>&1 &
  disown

  if wait_for "LM Studio" lm_studio_up; then
    MODEL=$(lms ls 2>/dev/null | grep "✓ LOADED" | head -1 | awk '{print $1}')
    printf "✓ LM Studio: running (model: %s)\n" "$MODEL"
    return 0
  fi
  printf "  see %s/lm-studio.log for details\n" "$LOG_DIR"
  return 1
}

# ── TinySearch ──────────────────────────────────────────────────────
tinysearch_up() {
  curl -sf -o /dev/null -w "%{http_code}" \
    http://localhost:8000/mcp \
    -X POST \
    -H "Content-Type: application/json" \
    -H "Accept: application/json, text/event-stream" \
    -d '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"verify","version":"0.1"}}}' \
    2>/dev/null | grep -q "200"
}

check_tinysearch() {
  if tinysearch_up; then
    printf "✓ TinySearch: responding on :8000 (streamable-http)\n"
    return 0
  fi

  printf "✗ TinySearch: not responding on :8000 — starting it...\n"
  # tinysearch.sh reads ./configs/research_config.json relative to $PWD,
  # so it must be launched from the project root.
  ( cd "$PROJECT_ROOT" && nohup bash "$SCRIPT_DIR/tinysearch.sh" > "$LOG_DIR/tinysearch.log" 2>&1 & disown )

  if wait_for "TinySearch" tinysearch_up; then
    printf "✓ TinySearch: responding on :8000 (streamable-http)\n"
    return 0
  fi
  printf "  see %s/tinysearch.log for details\n" "$LOG_DIR"
  return 1
}

# ── HindSight ───────────────────────────────────────────────────────
hindsight_api_up() {
  curl -sf -o /dev/null http://localhost:8888 2>/dev/null
}

hindsight_ui_up() {
  curl -sf -o /dev/null http://localhost:9999 2>/dev/null
}

hindsight_up() {
  hindsight_api_up && hindsight_ui_up
}

start_hindsight_container() {
  # hindsight.sh creates the container with `--name hindsight`. If it
  # already exists (e.g. previously stopped) re-running the script would
  # fail with a name conflict, so just start the existing container instead.
  if docker inspect hindsight >/dev/null 2>&1; then
    docker start hindsight
  else
    nohup bash "$SCRIPT_DIR/hindsight.sh" > "$LOG_DIR/hindsight.log" 2>&1 &
    disown
  fi
}

check_hindsight() {
  if hindsight_up; then
    printf "✓ HindSight API: responding on :8888\n"
    printf "✓ HindSight UI: responding on :9999\n"
    return 0
  fi

  printf "✗ HindSight: not responding — starting it...\n"
  start_hindsight_container

  if wait_for "HindSight" hindsight_up; then
    printf "✓ HindSight API: responding on :8888\n"
    printf "✓ HindSight UI: responding on :9999\n"
    return 0
  fi
  printf "  see %s/hindsight.log for details (or: docker logs hindsight)\n" "$LOG_DIR"
  return 1
}

# ── run checks ───────────────────────────────────────────────────────
check_lm_studio || FAIL=1
check_tinysearch || FAIL=1
check_hindsight || FAIL=1

if [ "$FAIL" -eq 0 ]; then
  printf "\nAll services healthy.\n"
else
  printf "\nOne or more services could not be started. Check the logs above.\n"
fi

exit $FAIL

#!/usr/bin/env bash
# Manual smoke test: two base DSH instances side by side (plan F5, see docs/OPERATIONS.pt-BR.md §2).
#
# Not part of `make verify` or CI: it starts real containers and needs Docker on the host.
# It only removes the containers and volumes of the two projects it creates (unique names),
# never the default project or any bind-mounted host folder.
#
# Usage:
#   make multi-smoke                # real run
#   DRY_RUN=1 make multi-smoke      # print the docker commands without running them
set -euo pipefail

DRY_RUN="${DRY_RUN:-0}"
PORT_A="${MULTI_SMOKE_PORT_A:-3091}"
DESKTOP_A="${MULTI_SMOKE_DESKTOP_A:-6091}"
PORT_B="${MULTI_SMOKE_PORT_B:-3092}"
DESKTOP_B="${MULTI_SMOKE_DESKTOP_B:-6092}"
WAIT_SECONDS="${MULTI_SMOKE_WAIT_SECONDS:-180}"

suffix="$$"
PROJECT_A="dsh-smoke-a-${suffix}"
PROJECT_B="dsh-smoke-b-${suffix}"
NAME_RE='^[a-z0-9][a-z0-9_-]*$'

cd "$(dirname "$0")/.."

fail() { echo "multi-smoke: FAIL: $*" >&2; exit 1; }

for name in "$PROJECT_A" "$PROJECT_B"; do
  printf '%s\n' "$name" | grep -Eq "$NAME_RE" || fail "invalid project name: $name"
done
[ "$PORT_A" != "$PORT_B" ] && [ "$DESKTOP_A" != "$DESKTOP_B" ] || fail "instances need distinct ports"

run() {
  if [ "$DRY_RUN" = "1" ]; then
    echo "+ $*"
  else
    "$@"
  fi
}

# Compose commands for one instance. DSH_WORKSPACE is unset on purpose so each
# instance uses its own named volume, never a host folder.
compose_for() {
  local project="$1" port="$2" desktop="$3"
  shift 3
  if [ "$DRY_RUN" = "1" ]; then
    echo "+ env -u DSH_WORKSPACE DSH_PORT=$port DSH_DESKTOP_PORT=$desktop docker compose -p $project -f compose.yaml $*"
    return 0
  fi
  env -u DSH_WORKSPACE DSH_PORT="$port" DSH_DESKTOP_PORT="$desktop" \
    docker compose -p "$project" -f compose.yaml "$@"
}

cleanup() {
  for project in "$PROJECT_A" "$PROJECT_B"; do
    if [ "$DRY_RUN" = "1" ]; then
      echo "+ docker compose -p $project down --volumes --remove-orphans"
    else
      docker compose -p "$project" -f compose.yaml down --volumes --remove-orphans >/dev/null 2>&1 || true
    fi
  done
}
trap cleanup EXIT

wait_healthy() {
  local project="$1" port="$2" elapsed=0 status
  while [ "$elapsed" -lt "$WAIT_SECONDS" ]; do
    status="$(docker compose -p "$project" -f compose.yaml ps --format json 2>/dev/null | grep -o '"Health":"[a-z]*"' | head -1 || true)"
    case "$status" in
      *'"healthy"'*) return 0 ;;
    esac
    sleep 5
    elapsed=$((elapsed + 5))
  done
  fail "$project not healthy after ${WAIT_SECONDS}s (port $port)"
}

echo "multi-smoke: projects $PROJECT_A (web $PORT_A, desktop $DESKTOP_A) and $PROJECT_B (web $PORT_B, desktop $DESKTOP_B)"

if [ "$DRY_RUN" = "1" ]; then
  compose_for "$PROJECT_A" "$PORT_A" "$DESKTOP_A" up --detach --no-build
  compose_for "$PROJECT_B" "$PORT_B" "$DESKTOP_B" up --detach --no-build
  echo "+ wait until both report healthy"
  echo "+ curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:$PORT_A/   (expect 401)"
  echo "+ curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:$PORT_B/   (expect 401)"
  echo "+ compare the two 'dsh web:' tokens in the logs (must differ)"
  echo "multi-smoke: dry run finished, nothing executed"
  exit 0
fi

compose_for "$PROJECT_A" "$PORT_A" "$DESKTOP_A" up --detach --no-build
compose_for "$PROJECT_B" "$PORT_B" "$DESKTOP_B" up --detach --no-build

wait_healthy "$PROJECT_A" "$PORT_A"
wait_healthy "$PROJECT_B" "$PORT_B"

for port in "$PORT_A" "$PORT_B"; do
  code="$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${port}/" || true)"
  [ "$code" = "401" ] || fail "port $port answered $code without token (expected 401)"
done

token_a="$(docker compose -p "$PROJECT_A" -f compose.yaml logs --no-color 2>/dev/null | grep -o 'dsh web:.*token=[^ ]*' | tail -1 || true)"
token_b="$(docker compose -p "$PROJECT_B" -f compose.yaml logs --no-color 2>/dev/null | grep -o 'dsh web:.*token=[^ ]*' | tail -1 || true)"
[ -n "$token_a" ] && [ -n "$token_b" ] || fail "missing 'dsh web:' launch URL in logs"
[ "$token_a" != "$token_b" ] || fail "both instances printed the same launch token"

echo "multi-smoke: PASS (two isolated instances, distinct tokens, 401 without token)"

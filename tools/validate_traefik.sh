#!/usr/bin/env bash
# Validate an existing Docker Compose deployment without printing secrets or logs.
set -uo pipefail

COMPOSE_DIR="${1:-.}"
ROUTE_HOST="${ROUTE_HOST:-whoami.localhost}"
ROUTE_PORT="${ROUTE_PORT:-80}"
CHECK_HTTP="${CHECK_HTTP:-1}"
FAILURES=0

if ! [[ "$ROUTE_PORT" =~ ^[0-9]+$ ]] || (( ROUTE_PORT < 1 || ROUTE_PORT > 65535 )); then
  printf 'FAIL: ROUTE_PORT must be an integer from 1 to 65535\n' >&2
  exit 2
fi

pass() {
  printf 'PASS: %s\n' "$1"
}

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  FAILURES=$((FAILURES + 1))
}

if ! cd "$COMPOSE_DIR"; then
  printf 'FAIL: Compose directory is unavailable: %s\n' "$COMPOSE_DIR" >&2
  exit 2
fi
for command in docker curl grep; do
  if ! command -v "$command" >/dev/null 2>&1; then
    printf 'FAIL: required command is unavailable: %s\n' "$command" >&2
    exit 2
  fi
done
if ! docker compose version >/dev/null 2>&1; then
  printf 'FAIL: Docker Compose v2 is unavailable\n' >&2
  exit 2
fi
if ! docker info >/dev/null 2>&1; then
  printf 'FAIL: Docker daemon is unavailable or access is denied\n' >&2
  exit 2
fi

if docker compose config --quiet; then
  pass 'Docker Compose configuration parses successfully'
else
  printf 'FAIL: Docker Compose configuration is invalid\n' >&2
  exit 1
fi
CONFIG=$(docker compose config 2>/dev/null) || exit 2
if grep -q '/var/run/docker.sock' <<<"$CONFIG"; then
  fail 'Docker socket is mounted'
else
  pass 'Docker socket is absent from the resolved Compose configuration'
fi
if grep -Eq '^[[:space:]]*privileged:[[:space:]]*true[[:space:]]*$' <<<"$CONFIG"; then
  fail 'A privileged container is configured'
else
  pass 'No privileged container is configured'
fi
if grep -Eq '^[[:space:]]*image:[[:space:]]*[^[:space:]]+:latest[[:space:]]*$' <<<"$CONFIG"; then
  fail 'A floating latest image is configured'
else
  pass 'No floating latest image is configured'
fi

CONTAINER_ID=$(docker compose ps -q traefik 2>/dev/null)
if [[ -z "$CONTAINER_ID" ]]; then
  printf 'FAIL: Traefik container is not created; run the documented local lab first\n' >&2
  exit 1
fi
if [[ "$(docker inspect --format '{{.State.Running}}' "$CONTAINER_ID" 2>/dev/null)" == 'true' ]]; then
  pass 'Traefik container is running'
else
  fail 'Traefik container is not running'
fi
[[ "$(docker inspect --format '{{.HostConfig.ReadonlyRootfs}}' "$CONTAINER_ID" 2>/dev/null)" == 'true' ]] \
  && pass 'Traefik root filesystem is read-only' \
  || fail 'Traefik root filesystem is not read-only'
[[ "$(docker inspect --format '{{.HostConfig.Privileged}}' "$CONTAINER_ID" 2>/dev/null)" == 'false' ]] \
  && pass 'Traefik is not privileged' \
  || fail 'Traefik is privileged'
docker inspect --format '{{json .HostConfig.CapDrop}}' "$CONTAINER_ID" 2>/dev/null \
  | grep -q 'ALL' \
  && pass 'Traefik drops all Linux capabilities' \
  || fail 'Traefik does not drop all Linux capabilities'
SECURITY_OPT=$(docker inspect --format '{{range .HostConfig.SecurityOpt}}{{println .}}{{end}}' "$CONTAINER_ID" 2>/dev/null)
if grep -Eq '^no-new-privileges(:|=)true$' <<<"$SECURITY_OPT" \
  && ! grep -Eq '^no-new-privileges(:|=)false$' <<<"$SECURITY_OPT"; then
  pass 'Traefik has no-new-privileges enabled'
else
  fail 'Traefik does not have no-new-privileges enabled'
fi
if docker inspect --format '{{json .Mounts}}' "$CONTAINER_ID" 2>/dev/null \
  | grep -q '/var/run/docker.sock'; then
  fail 'Running Traefik container has a Docker socket mount'
else
  pass 'Running Traefik container has no Docker socket mount'
fi

if [[ "$CHECK_HTTP" == '1' ]]; then
  if HTTP_STATUS=$(curl --fail --silent --show-error --max-time 10 \
    --output /dev/null --write-out '%{http_code}' \
    -H "Host: ${ROUTE_HOST}" "http://127.0.0.1:${ROUTE_PORT}/"); then
    if [[ "$HTTP_STATUS" == '200' ]]; then
      pass "Local HTTP route returns backend HTTP 200 for ${ROUTE_HOST}"
    else
      fail "Local HTTP route returned HTTP ${HTTP_STATUS}, expected backend HTTP 200"
    fi
  else
    fail "Local HTTP route request failed for ${ROUTE_HOST}"
  fi
else
  printf 'INFO: HTTP route check skipped because CHECK_HTTP=%s\n' "$CHECK_HTTP"
fi

printf 'INFO: ACME staging, production issuance, renewal, DNS, and rollback require separate evidence\n'
if (( FAILURES > 0 )); then
  printf 'RESULT: %d check(s) failed; do not mark the runbook lab-validated\n' "$FAILURES" >&2
  exit 1
fi
printf 'RESULT: automated checks passed; attach sanitized output and staging evidence to the lab report\n'

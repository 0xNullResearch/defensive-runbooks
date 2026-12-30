#!/usr/bin/env bash
# Execute the local Traefik runbook on an ephemeral GitHub-hosted Docker runner.
set -euo pipefail

LAB_DIR=$(mktemp -d)
cleanup() {
  if [[ -f "$LAB_DIR/compose.yml" ]]; then
    docker compose -f "$LAB_DIR/compose.yml" down --remove-orphans >/dev/null 2>&1 || true
  fi
  rm -rf "$LAB_DIR"
}
trap cleanup EXIT

cd "$LAB_DIR"
install -m 600 /dev/null acme.json
export ACME_EMAIL='admin@example.com'
read -r HTTP_PORT HTTPS_PORT < <(python3 - <<'PY'
import socket

with socket.socket() as http_socket, socket.socket() as https_socket:
    http_socket.bind(("127.0.0.1", 0))
    https_socket.bind(("127.0.0.1", 0))
    print(http_socket.getsockname()[1], https_socket.getsockname()[1])
PY
)
export HTTP_PORT HTTPS_PORT

cat > compose.yml <<'EOF'
services:
  traefik:
    image: traefik:v3.8.3
    restart: unless-stopped
    read_only: true
    cap_drop: [ALL]
    security_opt:
      - no-new-privileges:true
    tmpfs:
      - /tmp
    ports:
      - "127.0.0.1:${HTTP_PORT}:80"
      - "127.0.0.1:${HTTPS_PORT}:443"
    volumes:
      - ./traefik.yml:/etc/traefik/traefik.yml:ro
      - ./dynamic.yml:/etc/traefik/dynamic.yml:ro
      - ./acme.json:/acme.json
    command:
      - --certificatesresolvers.letsencrypt.acme.email=${ACME_EMAIL}
      - --certificatesresolvers.letsencrypt.acme.storage=/acme.json
      - --certificatesresolvers.letsencrypt.acme.tlschallenge=true
    networks: [web]

  whoami:
    image: traefik/whoami:v1.11.0
    restart: unless-stopped
    read_only: true
    cap_drop: [ALL]
    security_opt:
      - no-new-privileges:true
    networks: [web]

networks:
  web:
    driver: bridge
EOF

cat > traefik.yml <<'EOF'
log:
  level: INFO

api:
  dashboard: false

entryPoints:
  web:
    address: :80
  websecure:
    address: :443

providers:
  file:
    filename: /etc/traefik/dynamic.yml
EOF

cat > dynamic.yml <<'EOF'
http:
  routers:
    whoami-local:
      rule: Host(`whoami.localhost`)
      entryPoints: [web]
      service: whoami
  services:
    whoami:
      loadBalancer:
        servers:
          - url: http://whoami:80
EOF

docker compose config --quiet
docker compose up -d

BACKEND_READY=0
for _ in $(seq 1 30); do
  STATUS=$(curl --silent --output /dev/null --write-out '%{http_code}' \
    -H 'Host: whoami.localhost' "http://127.0.0.1:${HTTP_PORT}/" || true)
  if [[ "$STATUS" == '200' ]]; then
    BACKEND_READY=1
    break
  fi
  sleep 1
done
if [[ "$BACKEND_READY" != '1' ]]; then
  printf 'FAIL: local Traefik backend did not return HTTP 200 within 30 seconds\n' >&2
  exit 1
fi

ROUTE_PORT="$HTTP_PORT" bash "$GITHUB_WORKSPACE/tools/validate_traefik.sh" "$LAB_DIR"

TRAEFIK_CONTAINER_ID=$(docker compose ps -q traefik)
TRAEFIK_PID=$(docker inspect --format '{{.State.Pid}}' "$TRAEFIK_CONTAINER_ID")
if [[ "$TRAEFIK_PID" =~ ^[0-9]+$ ]] \
  && [[ "$(awk '$1 == "NoNewPrivs:" {print $2}' "/proc/${TRAEFIK_PID}/status" 2>/dev/null)" == '1' ]]; then
  printf 'PASS: Traefik main process has kernel NoNewPrivs=1\n'
else
  printf 'FAIL: Traefik main process does not have kernel NoNewPrivs=1\n' >&2
  exit 1
fi

docker compose down
if [[ -z "$(docker compose ps -q)" ]]; then
  printf 'PASS: documented docker compose down rollback removes lab containers\n'
else
  printf 'FAIL: lab containers remain after docker compose down\n' >&2
  exit 1
fi
printf 'RESULT: local Traefik container lab passed; ACME staging, DNS, renewal, and production remain untested\n'

# Traefik with Docker Compose and no Docker socket

| Field | Value |
| :--- | :--- |
| Reviewed | 2026-12-30 |
| Traefik | [`v3.8.3`](https://github.com/traefik/traefik/releases/tag/v3.8.3), published 2026-12-17 |
| Execution status | Automated local container path validated; ACME staging, DNS, renewal, and production untested |
| Key boundary | No `/var/run/docker.sock` mount and no Docker auto-discovery |

## Why the file provider

Mounting the Docker socket read-only does **not** make Docker API operations read-only; it can expose effective host-level control. This example uses the file provider so Traefik never receives the socket. The trade-off is manual router and service configuration instead of automatic container discovery.

## 1. Prepare a staging directory

```bash
sudo install -d -m 700 /opt/traefik
cd /opt/traefik
sudo install -m 600 /dev/null acme.json
```

Set the ACME registration email in the shell or an uncommitted `.env` file:

```bash
export ACME_EMAIL='admin@example.com'
```

Use a real mailbox you control for production. Keep `.env` out of Git.

## 2. `compose.yml`

```yaml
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
      - "80:80"
      - "443:443"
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
```

Only Traefik publishes ports. `whoami` is a diagnostic service, not a production application.

## 3. `traefik.yml`

```yaml
log:
  level: INFO

api:
  dashboard: false

entryPoints:
  web:
    address: :80
    http:
      redirections:
        entryPoint:
          to: websecure
          scheme: https
  websecure:
    address: :443

providers:
  file:
    filename: /etc/traefik/dynamic.yml
```

## 4. `dynamic.yml` for local validation

```yaml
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
```

The local router intentionally uses HTTP. The global HTTPS redirect is therefore disabled temporarily for the first local test: comment out the `redirections` block in `traefik.yml`, then restore it before the staging test.

## 5. Validate locally

```bash
docker compose config --quiet
docker compose up -d
docker compose ps
curl --fail -H 'Host: whoami.localhost' http://127.0.0.1/
docker compose logs --no-color traefik
```

Expected result: the `whoami` response shows request details and no ACME or provider errors appear in the Traefik log.

## 6. Configure an owned application for ACME staging

Replace the diagnostic service with your application. The following dynamic configuration uses the reserved hostname `app.example.com` and an internal application listener on port 8080:

```yaml
http:
  routers:
    application:
      rule: Host(`app.example.com`)
      entryPoints: [websecure]
      service: application
      tls:
        certResolver: letsencrypt
  services:
    application:
      loadBalancer:
        servers:
          - url: http://application:8080
```

Add the ACME staging directory as an additional Traefik command argument for the first certificate test:

```yaml
- --certificatesresolvers.letsencrypt.acme.caserver=https://acme-staging-v02.api.letsencrypt.org/directory
```

Confirm that public DNS points to the disposable staging host, TCP 80 and 443 are reachable, and the HTTP-to-HTTPS redirect is restored. Then run:

```bash
docker compose config --quiet
docker compose up -d
docker compose logs --no-color traefik
curl --head --location https://app.example.com
```

The staging certificate is intentionally untrusted by public browsers. Validate issuance and routing in logs; do not disable TLS verification as a permanent workaround. Remove the staging `caserver` argument only after the staging flow succeeds, then request the production certificate and retest with normal verification.

## 7. Production checklist

1. Replace every documentation hostname and service value with your own non-secret configuration.
2. Point public DNS A/AAAA records at the correct server. Remove an AAAA record if IPv6 is not actually reachable.
3. Restrict inbound access to required ports at both cloud and host firewalls. Do not expose the Traefik dashboard without a separate threat model and strong access control.
4. Back up `acme.json` as secret material; do not commit it or print its contents.
5. Monitor the Traefik release feed and rebuild with reviewed patch versions rather than floating `latest`. Record reviewed image digests in the execution report.
6. Verify certificate renewal before the operational environment depends on it.

## Rollback

```bash
docker compose down
```

Restore the previous Compose and configuration files from a backup, then start the previous release. Preserve `acme.json` during rollback. Record validation output, DNS state, ACME environment, image digests, and deviations in the [lab report](../templates/lab-report.md).

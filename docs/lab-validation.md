# Lab validation procedure

Static CI checks documentation structure and selected security invariants. They do not execute SSH hardening, start containers, issue certificates, or verify rollback. Use this procedure on a disposable environment before changing any runbook status to `lab-validated`.

## Evidence rules

- Use an owned disposable Ubuntu 24.04 VPS or VM with a snapshot and working console recovery.
- Keep production infrastructure and third-party targets out of scope.
- Record exact OS, package, image, and commit versions.
- Store raw evidence privately. Publish only sanitized output without public IP addresses, account names, email addresses, hostnames, tokens, keys, certificate account data, or logs containing sensitive data.
- A passing script is supporting evidence, not automatic approval. Record manual negative tests, limitations, cleanup, and rollback.
- Use `production-validated` only for actual production execution evidence; never infer it from a disposable lab.

## 1. Static repository validation

Run locally from the repository root:

```bash
python3 tools/validate_repository.py
bash -n tools/validate_vps_hardening.sh tools/validate_traefik.sh
git diff --check
```

The Python check validates local Markdown links, fenced Bash syntax, high-confidence secret patterns, and selected Traefik invariants. It does not contact targets or execute documented commands.

## 2. VPS hardening execution

Follow [VPS initial hardening](../runbooks/vps-initial-hardening.md). Keep the original SSH session open and verify a second key-based session before continuing.

After applying the runbook, run the read-only validator as the configured administrator:

```bash
chmod 700 tools/validate_vps_hardening.sh
./tools/validate_vps_hardening.sh ops
```

Replace `ops` only when the lab uses a different non-root administrator. The script requires root or non-interactive sudo, checks effective OpenSSH settings, UFW, Fail2ban, unattended-upgrades, and socket inspection capability. It does not modify the system or print socket details.

Manually record all of the following:

1. A new key-based SSH session succeeds.
2. Root SSH login fails.
3. Password authentication fails using a deliberate non-production test attempt.
4. Only intended inbound ports are allowed by UFW and the provider firewall.
5. Provider-console recovery works.
6. Snapshot restoration or documented rollback succeeds.
7. Temporary accounts, firewall exceptions, and lab resources are removed.

## 3. Traefik local execution

Follow [Traefik with Docker Compose and no Docker socket](../runbooks/traefik-file-provider.md) in the disposable lab. After `docker compose up -d`, run:

```bash
chmod 700 tools/validate_traefik.sh
./tools/validate_traefik.sh /opt/traefik
```

For a different local router hostname:

```bash
ROUTE_HOST=whoami.localhost ./tools/validate_traefik.sh /opt/traefik
```

To validate container controls without making the local HTTP request:

```bash
CHECK_HTTP=0 ./tools/validate_traefik.sh /opt/traefik
```

The script checks resolved Compose configuration and the running Traefik container. It does not print ACME account data or container logs. Docker and Docker Compose v2 must already be installed; the script does not install them or start services.

## 4. ACME staging and rollback evidence

Before considering the Traefik runbook lab-validated, additionally record:

- public DNS and TCP 80/443 reachability for the disposable staging host;
- successful ACME staging issuance with the staging `caserver` argument;
- restored HTTP-to-HTTPS redirect and correct routing;
- absence of provider errors in privately reviewed logs;
- certificate renewal evidence when available;
- removal of the staging argument before a separate production certificate test;
- successful `docker compose down`, restoration of prior configuration, and resource cleanup.

Do not publish `acme.json`, private keys, full logs, real registration email addresses, or production identifiers.

## 5. Status update acceptance

Copy [the lab report template](../templates/lab-report.md) into a private evidence workspace and complete every applicable section. Open a pull request containing only sanitized conclusions and the intended status change. The pull request must explicitly identify:

- executed steps and exact versions;
- automated validator results;
- manual negative tests;
- rollback result;
- deviations and remaining limitations;
- private evidence location and redaction method.

Without that evidence, retain `source-reviewed` or `configuration-reviewed` status even when static CI passes.

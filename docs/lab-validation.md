# Lab validation procedure

Documentation CI checks documentation structure, selected security invariants, and validator regression tests. The separate Lab Validation workflow executes the SSH hardening and local Traefik paths on ephemeral GitHub-hosted Ubuntu 24.04 runners. Provider recovery, ACME staging, production issuance, renewal, and production rollback remain outside that workflow's evidence boundary. Use this procedure before changing any runbook status to `lab-validated`.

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

## 2. GitHub-hosted automation evidence

The **Lab Validation** workflow contains two isolated jobs:

- `vps-hardening` installs the documented packages, creates a synthetic administrator and key, applies SSH/UFW/Fail2ban controls, runs connection-specific validation, tests successful key login and rejected root/password login, and executes the documented SSH/UFW rollback commands.
- `traefik-local` creates the documented Compose configuration without the local redirect override, maps container ports to dynamically allocated loopback-only host ports, starts pinned Traefik and whoami images, requires backend HTTP 200, checks running-container controls and kernel `NoNewPrivs=1`, and verifies `docker compose down` cleanup.

Review the actual run in **Actions → Lab Validation** before citing it. A successful run establishes only the automated paths listed above. It does not establish provider-console recovery, snapshot restoration, ACME staging, production certificate issuance, renewal, or production rollback.

### Recorded scoped evidence

[Lab Validation run 52732560851](https://github.com/0xNullResearch/defensive-runbooks/actions/runs/52732560851) completed successfully on 2026-12-30 at commit `3b0ffb52bdd381c06cfdeb9ce136a3c72176c913`:

- `vps-hardening`: effective SSH controls, UFW, Fail2ban, APT timers, successful key login, rejected root/password login, and documented SSH/UFW rollback passed on an ephemeral Ubuntu 24.04 runner.
- `traefik-local`: backend HTTP 200, running-container hardening, kernel `NoNewPrivs=1`, and `docker compose down` cleanup passed using dynamically allocated loopback-only ports.

Provider console and snapshot recovery, ACME staging, public DNS, certificate renewal, and production execution remain untested. Later changes require a new passing run before the same scoped status is retained.

## 3. VPS hardening execution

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

## 4. Traefik local execution

Follow [Traefik with Docker Compose and no Docker socket](../runbooks/traefik-file-provider.md) in the disposable lab. After `docker compose up -d`, run:

```bash
chmod 700 tools/validate_traefik.sh
./tools/validate_traefik.sh /opt/traefik
```

For a different local router hostname:

```bash
ROUTE_HOST=whoami.localhost ./tools/validate_traefik.sh /opt/traefik
```

For a loopback-only lab published on a non-default host port:

```bash
ROUTE_PORT=8080 ./tools/validate_traefik.sh /opt/traefik
```

To validate container controls without making the local HTTP request:

```bash
CHECK_HTTP=0 ./tools/validate_traefik.sh /opt/traefik
```

The script checks resolved Compose configuration and the running Traefik container. It does not print ACME account data or container logs. Docker and Docker Compose v2 must already be installed; the script does not install them or start services.

## 5. ACME staging and rollback evidence

Before considering the Traefik runbook lab-validated, additionally record:

- public DNS and TCP 80/443 reachability for the disposable staging host;
- successful ACME staging issuance with the staging `caserver` argument;
- restored HTTP-to-HTTPS redirect and correct routing;
- absence of provider errors in privately reviewed logs;
- certificate renewal evidence when available;
- removal of the staging argument before a separate production certificate test;
- successful `docker compose down`, restoration of prior configuration, and resource cleanup.

Do not publish `acme.json`, private keys, full logs, real registration email addresses, or production identifiers.

## 6. Status update acceptance

Copy [the lab report template](../templates/lab-report.md) into a private evidence workspace and complete every applicable section. Open a pull request containing only sanitized conclusions and the intended status change. The pull request must explicitly identify:

- executed steps and exact versions;
- automated validator results;
- manual negative tests;
- rollback result;
- deviations and remaining limitations;
- private evidence location and redaction method.

Without that evidence, retain `source-reviewed` or `configuration-reviewed` status even when static CI passes.

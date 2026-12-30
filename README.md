![0xNull Defensive Runbooks](assets/banner.svg)

# Defensive Runbooks

Operational security documentation from **0xNull** for isolated labs, owned infrastructure, and explicitly authorized review. Every runbook separates preflight, execution, validation, and rollback.

[![Scope: defensive](https://img.shields.io/badge/Scope-defensive_only-1267ed)](#scope-and-responsible-use)
[![Status: source-reviewed](https://img.shields.io/badge/Status-source--reviewed-050e20)](#verification-status)
[![License: MIT](https://img.shields.io/badge/License-MIT-1267ed)](#contributing-and-license)

## Repository map

| Artifact | Purpose | Verification status |
| :--- | :--- | :--- |
| [VPS initial hardening](runbooks/vps-initial-hardening.md) | Ubuntu 24.04 LTS, key-only SSH, UFW, Fail2ban, unattended security updates | Source-reviewed; requires a disposable VPS execution test |
| [Traefik without Docker socket](runbooks/traefik-file-provider.md) | File-provider routing, pinned images, reduced container privileges, ACME staging | Configuration-reviewed; requires local and staging execution tests |
| [Defensive web review checklist](checklists/defensive-web-review.md) | Input, SSRF, sessions, authorization, files, browser controls, evidence | Review aid; coverage depends on application scope |
| [Lab report template](templates/lab-report.md) | Reproducible scope, evidence, remediation, retest, and cleanup record | Markdown-reviewed |

## Start here

1. Define ownership or written authorization, target scope, stop conditions, and data-handling rules.
2. Work on a disposable VM or staging environment with a snapshot and a tested recovery path.
3. Replace documentation values with your own non-sensitive lab values. Never paste live secrets into a runbook or issue.
4. Record exact versions, commands, observed output, deviations, and rollback results in the [lab report](templates/lab-report.md).
5. Treat a runbook as a baseline, not as proof that the resulting system is secure.

## Configuration values

| Placeholder | Meaning | Public example |
| :--- | :--- | :--- |
| `ops` | Non-root administrator name | Replace with a lab account |
| `203.0.113.10` | Documentation-only IPv4 address from RFC 5737 | Never a real host |
| `app.example.com` | Reserved DNS hostname | Replace only in an owned environment |
| `admin@example.com` | Reserved documentation mailbox | Use a controlled mailbox for real ACME registration |
| `ACME_EMAIL` | Uncommitted runtime variable | Never commit a real mailbox if it identifies you |

## Verification status

The initial documents were **source-reviewed on 2026-12-30**. They are not labeled production-tested. Before operational use:

- validate commands against the exact OS, runtime, and provider versions;
- test recovery from a snapshot or provider console;
- run Traefik locally and against the ACME staging environment before production certificates;
- record actual execution evidence and update the document status through a reviewed pull request.

The Traefik example pins [`v3.8.3`](https://github.com/traefik/traefik/releases/tag/v3.8.3), published 2026-12-17, rather than floating `latest`. Review subsequent security releases before reuse.

## Related tooling

For a passive HTTP header and cookie baseline, use [`0xNullResearch/security-lab`](https://github.com/0xNullResearch/security-lab). It validates redirect targets, blocks non-public IP addresses by default, and emits human-readable or JSON reports. A clean header result does not establish application security.

## Scope and responsible use

These materials are defensive and intentionally exclude exploit payloads, credential capture, persistence, evasion, and unauthorized targeting. Use them only on systems you own or where explicit authorization covers the action.

Do not commit private keys, ACME account data, `.env` files, session cookies, tokens, captured traffic, production identifiers, personal data, or unredacted logs.

## Contributing and license

See [`CONTRIBUTING.md`](CONTRIBUTING.md) for document acceptance criteria and [`SECURITY.md`](SECURITY.md) for private vulnerability reporting. Commits follow Conventional Commits. Released under the [MIT License](LICENSE).

<sub>0xNull // Understand. Verify. Document.</sub>

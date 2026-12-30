![0xNull Defensive Runbooks](assets/banner.svg)

# Defensive Runbooks

Operational security documentation from **0xNull** for isolated labs, owned infrastructure, and explicitly authorized review. Every runbook separates preflight, execution, validation, and rollback.

[![Scope: defensive](https://img.shields.io/badge/Scope-defensive_only-1267ed)](#scope-and-responsible-use)
[![Documentation CI](https://github.com/0xNullResearch/defensive-runbooks/actions/workflows/documentation-ci.yml/badge.svg?branch=main)](https://github.com/0xNullResearch/defensive-runbooks/actions/workflows/documentation-ci.yml)
[![Lab Validation](https://github.com/0xNullResearch/defensive-runbooks/actions/workflows/lab-validation.yml/badge.svg?branch=main)](https://github.com/0xNullResearch/defensive-runbooks/actions/workflows/lab-validation.yml)
[![Status: source-reviewed](https://img.shields.io/badge/Status-source--reviewed-050e20)](#verification-status)
[![License: MIT](https://img.shields.io/badge/License-MIT-1267ed)](#contributing-and-license)

## Repository map

| Artifact | Purpose | Verification status |
| :--- | :--- | :--- |
| [VPS initial hardening](runbooks/vps-initial-hardening.md) | Ubuntu 24.04 LTS, key-only SSH, UFW, Fail2ban, unattended security updates | Automated path validated on ephemeral Ubuntu 24.04; provider recovery untested |
| [Traefik without Docker socket](runbooks/traefik-file-provider.md) | File-provider routing, pinned images, reduced container privileges, ACME staging | Automated local container path validated; ACME staging and renewal untested |
| [Defensive web review checklist](checklists/defensive-web-review.md) | Input, SSRF, sessions, authorization, files, browser controls, evidence | Review aid; coverage depends on application scope |
| [Lab report template](templates/lab-report.md) | Reproducible scope, evidence, remediation, retest, and cleanup record | Markdown-reviewed; private manual evidence remains scope-dependent |
| [Lab validation procedure](docs/lab-validation.md) | Execution, negative tests, sanitized evidence, rollback, and status acceptance | Scoped automated evidence recorded; provider and ACME evidence outstanding |
| [Repository validator](tools/validate_repository.py) | Local links, Bash syntax, secret patterns, and Traefik safety invariants | Static CI; no target execution |
| [VPS validator](tools/validate_vps_hardening.sh) | Read-only effective SSH, UFW, Fail2ban, and update checks | Requires an already hardened disposable Ubuntu 24.04 lab |
| [Traefik validator](tools/validate_traefik.sh) | Resolved Compose and running-container security controls | Requires an existing local Docker Compose lab |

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

The initial documents were **source-reviewed on 2026-12-30**. [Lab Validation run 52732560851](https://github.com/0xNullResearch/defensive-runbooks/actions/runs/52732560851) subsequently passed the scoped automated VPS and local Traefik paths. They are not labeled production-tested. Before operational use:

- validate commands against the exact OS, runtime, and provider versions;
- test recovery from a snapshot or provider console;
- run Traefik against ACME staging and test renewal before production certificates;
- record actual execution evidence and update the document status through a reviewed pull request.

The Traefik example pins [`v3.8.3`](https://github.com/traefik/traefik/releases/tag/v3.8.3), published 2026-12-17, rather than floating `latest`. Review subsequent security releases before reuse.

Static repository validation:

```bash
python3 -m pip install zizmor==1.34.0
python3 -m zizmor .github/workflows
python3 tools/validate_repository.py
python3 -m unittest discover -s tests -p 'test_*.py' -v
bash -n tools/validate_vps_hardening.sh tools/validate_traefik.sh \
  .github/scripts/run-vps-lab.sh .github/scripts/run-traefik-lab.sh
git diff --check
```

Documentation CI runs static checks and validator regression tests on pull requests. A separate **Lab Validation** workflow executes the SSH/UFW/Fail2ban runbook on an ephemeral GitHub-hosted Ubuntu 24.04 runner and the Traefik configuration in local Docker Compose. These jobs use synthetic credentials and loopback only; they do not test provider recovery, ACME staging, production issuance, or renewal.

Use the [lab validation procedure](docs/lab-validation.md) for evidence boundaries. A workflow definition alone is not execution evidence; review the actual run before changing verification status.

## Related tooling

For a passive HTTP header and cookie baseline, use [`0xNullResearch/security-lab`](https://github.com/0xNullResearch/security-lab). It validates redirect targets, blocks non-public IP addresses by default, emits human-readable, JSON, and SARIF 2.1.0 reports, and provides a Code Scanning Action. A clean header result does not establish application security.

## Scope and responsible use

These materials are defensive and intentionally exclude exploit payloads, credential capture, persistence, evasion, and unauthorized targeting. Use them only on systems you own or where explicit authorization covers the action.

Do not commit private keys, ACME account data, `.env` files, session cookies, tokens, captured traffic, production identifiers, personal data, or unredacted logs.

## Contributing and license

See [`CONTRIBUTING.md`](CONTRIBUTING.md) for document acceptance criteria and [`SECURITY.md`](SECURITY.md) for private vulnerability reporting. Commits follow Conventional Commits. Released under the [MIT License](LICENSE).

<sub>0xNull // Understand. Verify. Document.</sub>

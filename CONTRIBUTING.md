# Contributing

## Document acceptance criteria

Every operational runbook must include:

1. target versions, review date, required access, and execution status;
2. a threat model or explicit security boundary;
3. preflight checks, snapshots, and recovery access;
4. copyable commands using non-identifying documentation values;
5. validation commands and expected outcomes;
6. limitations, stop conditions, and rollback steps;
7. no secrets, personal data, production identifiers, or unauthorized targets.

Mark content as `source-reviewed`, `lab-validated`, or `production-validated` only when matching evidence exists. Do not silently upgrade a verification status.

## Workflow

```bash
git switch main
git pull --ff-only
git switch -c docs/vps-hardening-validation
```

Run static validation and inspect the complete diff before opening a pull request:

```bash
python3 tools/validate_repository.py
bash -n tools/validate_vps_hardening.sh tools/validate_traefik.sh
git diff --check
git diff --stat
```

Validate command blocks in a disposable environment whenever possible. Record exact versions and observed output in the pull request. For configuration-only review, state clearly that execution was not performed.

## Commits

Use English Conventional Commits:

```text
docs: add ubuntu vps hardening baseline
fix: correct fail2ban validation command
sec: remove docker socket from traefik example
test: validate traefik configuration in staging
```

Never commit `.env`, private keys, `acme.json`, credentials, cookies, tokens, captured traffic, personal service identifiers, or unredacted logs. Use `example.com` and RFC 5737 addresses for public examples.

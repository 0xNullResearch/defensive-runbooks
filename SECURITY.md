# Security Policy

## Supported content

The latest reviewed commit on `main` receives documentation and safety corrections. Each runbook records its own review date, target versions, and execution status; a recent commit does not make an older configuration universally safe.

## Reporting a vulnerability

Use GitHub **Security → Report a vulnerability** for a private report. Include:

- the affected document, section, and immutable commit SHA;
- the unsafe assumption, impact, and realistic preconditions;
- a minimal reproduction using synthetic data or an owned disposable lab;
- a proposed documentation or configuration correction, if available.

Do not include live credentials, private keys, ACME account files, personal data, production identifiers, or third-party targets. Do not test against systems without explicit authorization.

## Disclosure boundaries

Reports about unsafe commands, secret exposure, missing rollback steps, misleading verification claims, or vulnerable pinned versions are in scope. General product vulnerabilities belong with the relevant upstream vendor unless this repository introduces an independent unsafe configuration.

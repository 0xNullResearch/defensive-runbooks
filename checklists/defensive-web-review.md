# Defensive web security review checklist

Use this checklist on your own applications or within explicit written authorization. It is a review aid, not an exploit playbook or a guarantee of coverage.

## Scope and data handling

- [ ] Record hosts, environments, accounts, techniques, rate limits, and exclusions.
- [ ] Use synthetic users and data; avoid production personal data and third-party services.
- [ ] Define stop conditions, evidence storage, secret redaction, and cleanup.
- [ ] Capture exact application and dependency versions for reproduction.

## Input and output boundaries

- [ ] Validate type, length, range, and allowed structure on the server side.
- [ ] Encode output for the actual context: HTML, attribute, JavaScript, URL, CSS, or shell.
- [ ] Prefer framework auto-escaping and safe APIs; do not concatenate trusted and untrusted contexts.
- [ ] Use parameterized queries and ORM-safe bindings for every SQL value.
- [ ] Normalize paths after decoding, enforce an allowlisted base directory, and avoid user-controlled filesystem paths.
- [ ] Reject unexpected content types and request sizes before expensive parsing.

## Server-side requests and network access

- [ ] Allowlist required schemes, hosts, and ports for outbound requests.
- [ ] Resolve and recheck every redirect; block loopback, link-local, private, and metadata addresses unless explicitly required.
- [ ] Separate egress networks from management and metadata services.
- [ ] Apply connect/read timeouts, response-size limits, and bounded redirect counts.
- [ ] Treat DNS rebinding and alternate IP representations as review cases, not theoretical edge cases.

## Authentication and sessions

- [ ] Verify password hashing, MFA recovery, reset-token entropy, expiry, and single use.
- [ ] Invalidate sessions on logout, password reset, privilege change, and suspected compromise.
- [ ] Review `Secure`, `HttpOnly`, `SameSite`, domain, path, and lifetime cookie attributes.
- [ ] Do not place session tokens in URLs, logs, browser storage, or analytics events.
- [ ] Compare error behavior and timing for account-enumeration risks without testing third-party accounts.

## Authorization

- [ ] Enforce object-, function-, and tenant-level authorization on the server for every request.
- [ ] Test horizontal access between two synthetic users in the same role.
- [ ] Test vertical access using a low-privilege synthetic account.
- [ ] Do not trust hidden fields, disabled UI controls, client-side role claims, or predictable identifiers.
- [ ] Log authorization failures without logging sensitive object contents.

## Files, templates, and deserialization

- [ ] Allowlist upload extensions and MIME signatures, generate server-side names, and store outside the web root.
- [ ] Keep uploaded content non-executable and scan or transform it in an isolated worker.
- [ ] Avoid unsafe template evaluation and language-specific unsafe deserializers.
- [ ] Run parsers with least privilege, resource limits, and no unnecessary network access.

## Browser and transport controls

- [ ] Deploy CSP deliberately; remove `unsafe-eval` and minimize `unsafe-inline` rather than copying a permissive policy.
- [ ] Use HSTS only after HTTPS works for the intended host and subdomain scope.
- [ ] Set `X-Content-Type-Options: nosniff`, an explicit `Referrer-Policy`, and a minimal `Permissions-Policy`.
- [ ] Review CORS origins, credentials, methods, and headers with exact allowlists.
- [ ] Check caching of authenticated responses and sensitive API output.

## Evidence and remediation

For each observation record the affected endpoint, preconditions, minimal reproduction, expected and actual behavior, security impact, and confidence. Separate an observed misconfiguration from demonstrated exploitability.

Recommend the smallest effective fix, add a regression test, retest with the same method, and document residual risk. Remove test accounts, uploaded files, temporary tokens, firewall exceptions, and captured sensitive data after the review.

For the first passive baseline, use the public [`security-lab` HTTP header audit](https://github.com/0xNullResearch/security-lab) or a locally reviewed equivalent. A clean header result does not establish application security. Record observations in the [lab report](../templates/lab-report.md).

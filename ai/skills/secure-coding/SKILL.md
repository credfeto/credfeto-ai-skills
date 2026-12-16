---
name: credfeto-secure-coding
description: Handle secrets, validate untrusted input (including fuzz findings on it), sanitise output, model threats, and scan dependencies for vulnerabilities. Use whenever writing code that handles credentials, accepts external input (user input, API requests, file contents, env vars, message queues), produces output containing external data, exposes an endpoint, or introduces a new trust boundary.
---

# Secure Coding Practices

## Secrets and Credentials

- Never commit secrets, credentials, API keys, tokens, or passwords.
- If a secret is accidentally committed, treat it as compromised immediately: rotate it and purge it from history.
- Use environment variables, secrets managers, or platform vaults for all runtime secrets.
- Refer to the current repository's own AI instructions for its project-specific secrets management approach.
- Never read or print secret-bearing files (`.env`, `.database`, `.claude/`) and write repo searches to exclude them.

## Reporting Security Bugs Found by Agents

- Raise a security bug an agent finds as an ordinary public GitHub issue; it never needs a private-disclosure route, because anything an AI can find is effectively public already.

## Input Validation

- Validate all external input (user input, API requests, file contents, env vars, message queues) at the entry boundary before use.
- Reject input that does not conform to the expected shape, type, range, or format; never silently fix or guess malformed input.
- Cover the code that parses or validates external input with property-based tests, and with a coverage-guided fuzz harness where the input is complex or binary.

### Fuzz Findings on Untrusted Input

- A crash, hang, unbounded memory use or unexpected exception that a property-based test or fuzz run finds in code reachable from untrusted input is a security bug, not only a correctness bug: it is at least a denial of service.
- Every failure a property-based test or fuzz run finds becomes a deterministic regression test before it is fixed: reproduce it from its seed or crash input, write an example-based regression test using the shrunk or minimised input and check that it fails, then fix the code so the regression test and the property pass, and sweep the repository for other occurrences of the same construct as for any bug. Never make a finding go away by narrowing the generator or skipping the input, unless the input is outside the documented domain; then correct the generator and say why in the commit message.
- When the finding is outside the current change, raise it as a public GitHub issue (see Reporting Security Bugs Found by Agents), with the minimised input and the seed or crash file name needed to reproduce it.

## Output Sanitisation

- Sanitise all output containing external data for its context (HTML encoding, parameterised queries, shell escaping).
- Never construct queries, commands, or markup by string-concatenating untrusted input.

## Threat Modelling

- For any new feature handling data, exposing an endpoint, or introducing a trust boundary: model threats before writing code (who can call it, what can they send, what can go wrong). Document significant threats and mitigations.

## Dependency Vulnerability Scanning

- Scan dependencies for known vulnerabilities in CI; assess and resolve promptly.
- Refer to the current repository's own AI instructions for its project-specific scanning tool.

## GitHub Actions Workflow Scanning

- Scan GitHub Actions workflows and composite actions with zizmor in CI; a clean run is required, and any finding fails the check.

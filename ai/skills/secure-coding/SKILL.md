---
name: credfeto-secure-coding
description: Handle secrets and keep their plaintext out of AI agents' reach, validate untrusted input (including fuzz testing it), sanitise output, model threats, and scan dependencies for vulnerabilities. Use whenever writing code that handles credentials, accepts external input (user input, API requests, file contents, env vars, message queues), produces output containing external data, exposes an endpoint, or introduces a new trust boundary.
---

# Secure Coding Practices

## Secrets and Credentials

- Never commit secrets, credentials, API keys, tokens, or passwords.
- If a secret is accidentally committed, treat it as compromised immediately: rotate it and purge it from history.
- Use environment variables, secrets managers, or platform vaults for all runtime secrets.
- Refer to the current repository's own AI instructions for its project-specific secrets management approach.
- Never read or print secret-bearing files (`.env`, `.database`, `.claude/`) and write repo searches to exclude them.

## Exclude Secret-Bearing Files From Repo Searches (MANDATORY)

`.env`, `.env.*`, `*.env`, `.database`, any `.claude/` directory, and any file the repository's local AI instructions mark as secret-bearing hold credentials or private configuration. Never let a repository-wide search read them, whether via Bash or a built-in tool:

- `grep`/`rg`: add `--exclude='.env' --exclude='.env.*' --exclude='*.env' --exclude='.database' --exclude-dir='.claude'` (rg: `-g '!.env*' -g '!*.env' -g '!.database' -g '!.claude/'`).
- `find`: add `-not -path '*/.claude/*' -not -name '.env*' -not -name '*.env' -not -name '.database'`.
- `Glob`/`Grep` tools: use a pattern that cannot match them, or filter the result before reading any file.
- Never `cat`, `Read`, or print one of these files; if a value from it is genuinely needed, ask the user to run the command themselves.

The pre-execution deny hooks are the backstop for this rule, not the first line of defence: a denied search means the command was written wrongly, not that the hook is over-strict.

## Keep Secrets Out of AI Reach (MANDATORY)

Agents with shell or API access read configuration, environment files and logs as a matter of course, so a secret they can read is a secret they can leak. Design every feature that handles a secret so that no AI agent can obtain its plaintext through the filesystem or any API it can call.

- Where only a check is needed (a bearer token, API key or password that a client presents), store only a hash of it and compare hashes in constant time. Use SHA-256 for long random tokens and a slow password hash (bcrypt or Argon2) for human-chosen passwords. Never store the usable secret, not even in a secrets file or rendered configuration.
- Generate a secret on the human's own machine and give the plaintext only to the client that presents it; the service side receives only the hash.
- When raising an issue or reviewing a change, flag any design that keeps a usable secret where a hash would do, and say which hash-only alternative fits.
- Raise a security issue on the repository (labelled `Security`) for any design in which an agent could obtain a secret's plaintext, for example from a configuration file, an environment file, a log, a dump of rendered configuration or an admin API. Describe where the secret is exposed; never include its value.

## Reporting Security Bugs Found by Agents

- Raise a security bug an agent finds as an ordinary public GitHub issue; it never needs a private-disclosure route, because anything an AI can find is effectively public already.

## Input Validation

- Validate all external input (user input, API requests, file contents, env vars, message queues) at the entry boundary before use.
- Reject input that does not conform to the expected shape, type, range, or format; never silently fix or guess malformed input.
- Cover the code that parses or validates external input with property-based tests, and with a coverage-guided fuzz harness where the input is complex or binary.

### Fuzz Testing Input Handling (MANDATORY)

Every repository, in every language, covers its input-handling code with generated-input tests: property-based tests first, and coverage-guided fuzzing to catch what they miss.

- Cover code that accepts input from outside the process (parsers, deserialisers, decoders, validators, protocol and message handlers, file format readers and command-line argument handling), and pure functions with a rule that holds for every input (a round trip, an invariant, idempotence, or agreement with a simpler reference implementation). Code whose only behaviour is calling infrastructure (a database, a network service) is out of scope.
- Put property-based tests in the normal unit test project, so they run on every build, coverage counts them and a failure fails the build.
- State each property as a rule checked by an independent oracle (a round trip, an invariant, or a reference model), never by working out the expected value with the code under test.
- Generate the whole documented input domain, boundaries included (empty, `null` where the type allows it, minimum and maximum values, whitespace, non-ASCII text and maximum lengths), and test the rejection of invalid input with a generator of its own. Build generators from the framework's combinators so a failing input can be shrunk, and avoid filters that throw most generated values away.
- Use a fixed iteration count, never a time-based run. Let a failure report its seed and shrunk counterexample, never catch or rewrap the framework's failure, and never commit a fixed seed to make a property pass; a fixed seed belongs only in the regression test for a finding.
- Add a coverage-guided fuzz harness where property-based tests cannot reach: code that reads complex structured or binary input, or code where a property-based finding suggests more remain.
- Keep a fuzz harness apart from the unit tests, so the normal test run never runs it and coverage is never measured from it.
- Time-box every fuzz run: at most 60 seconds per target locally and at most 10 minutes per target in CI. Never start an unbounded run.
- A fuzz run never gates merge: it is never a required check, and its result never blocks a PR.
- Commit a small seed corpus of valid inputs beside the harness. Never commit the corpus a run grows or its crash files; a crash input reaches the repository only inside the regression test written for it.
- Run a harness locally only when the work adds or changes it or the code it targets, or the work item asks for a run.
- The tools to propose are CsCheck (FsCheck in F# or where already used) with SharpFuzz for .NET, fast-check with Jazzer.js for JavaScript and TypeScript, and Hypothesis with Atheris for Python; shell scripts use edge-case input tests. These are not pre-approved: adding one to a repository that does not already reference it needs explicit human approval.

### Fuzz Findings on Untrusted Input

- A crash, hang, unbounded memory use or unexpected exception that a property-based test or fuzz run finds in code reachable from untrusted input is a security bug, not only a correctness bug: it is at least a denial of service.
- Every failure a property-based test or fuzz run finds becomes a deterministic regression test before it is fixed: reproduce it from its seed or crash input, write an example-based regression test in the normal unit test project using the shrunk or minimised input and check that it fails, then fix the code so the regression test and the property pass, and sweep the repository for other occurrences of the same construct as for any bug. Never make a finding go away by narrowing the generator or skipping the input, unless the input is outside the documented domain; then correct the generator and say why in the commit message.
- When the finding is outside the current change, search open and closed issues for it first (by symptom, affected component and construct). If no open issue matches, raise it as a public GitHub issue (see Reporting Security Bugs Found by Agents), with the minimised input and the seed or crash file name needed to reproduce it. Only an open match serves as the tracking issue; cite a closed match as context and link it from the new issue as a regression.
- Do not silently fix a bug that already existed outside the current change: list it in your hand-off report and let the human decide whether to fix it in the current work (an unattended run makes sure an open issue exists, notes it on the pull request and does not fix it). A pre-existing bug that causes the current CI failure, or stops the current change passing its build or tests (including one the change's new code merely exposes), is in scope and is fixed as part of the current work.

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

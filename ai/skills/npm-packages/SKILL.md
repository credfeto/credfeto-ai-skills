---
name: credfeto-npm-packages
description: Manage npm/JavaScript/TypeScript packages safely. Require human approval after a security review for new packages, pin package versions exactly, install with npm ci --ignore-scripts, run npm commands in the permitted plain form, write property-based tests with fast-check and fuzz harnesses with Jazzer.js, configure StrykerJS mutation testing, and resolve version conflicts during a merge or rebase. Use whenever adding, updating, installing, or reviewing npm packages or entries in package.json, running npm commands, writing fast-check or Jazzer.js tests, configuring or running StrykerJS, or resolving package-lock.json conflicts during a merge or rebase.
---

# NPM Package Version Management

## New Package Approval (MANDATORY)

Adding any new npm package requires explicit human approval after a full security review. This applies regardless of how small, trivial, or transitive the package seems, and regardless of how urgently it's needed. Exception: a package a pre-commit component tool's own output (e.g. `npm audit`) demands as the specific fix for its failure; see [Conflict Resolution](#conflict-resolution-pre-commitcomponent-tool-mandated-package-changes-mandatory) below. Before requesting approval, review:

- **Provenance**: the source repository and publisher/maintainer identity, confirming the registry listing genuinely matches the claimed upstream project (guard against typosquatting and dependency confusion).
- **Known vulnerabilities**: published advisories/CVEs for the exact proposed version and its transitive dependencies.
- **Maintenance health**: last release date, responsiveness to reported security issues, whether the project is archived, deprecated, or effectively unmaintained.
- **Licence**: confirm it is compatible with the project.
- **Footprint**: what it pulls in transitively, and whether that is proportionate to the problem being solved.

Present the human with, and wait for their explicit sign-off before touching `package.json`, the lock file, or adding any import that depends on the package:

- **P1.** Package name, proposed version, and links to its source repository and registry listing.
- **P2.** The findings of the security review above.
- **P3.** Why it's needed: what it does that the standard library, an already-owned Credfeto/FunFair package, or an existing dependency cannot.
- **P4.** Alternatives considered and why they were rejected.

If working from a GitHub issue or PR, follow the Blocked Label workflow: post the review as a comment, add `Blocked`, and do not proceed until an explicit human approval comment exists and `Blocked` is removed. Otherwise, ask the human directly and wait for an unambiguous go-ahead (`approved` / `lgtm`).

## Conflict Resolution: Pre-Commit/Component-Tool-Mandated Package Changes (MANDATORY)

Pre-commit and its component tools are configured by humans, so a tool-reported error (e.g. from `npm audit`) demanding a specific package change is itself a human-authorised instruction, not a discretionary choice by the agent. When a tool's own output pins down the exact remediation, adding a package reference, changing an existing reference's metadata or version, or removing one, apply the fix and proceed without pausing for a fresh approval round-trip, even when it introduces a package not previously referenced anywhere in the repo.

This does not remove the security review, only the wait:

- Still carry out the full security review from [New Package Approval](#new-package-approval-mandatory) above for any package this newly introduces to the repo.
- If the review finds a genuine blocker (a known vulnerability advisory, a provenance/typosquat mismatch, an incompatible licence, or a maintenance status so poor the package cannot be trusted), this exception does not apply: fall back to the full approval-and-wait process above, since the tool's output cannot have authorised a fix its own security review flags as unsafe.
- If the review finds no blocker: post the findings for visibility and proceed with the fix and the current work without waiting for sign-off. If working from a GitHub issue or PR, post them as a normal comment; do not follow the Blocked Label workflow for this case. If not (no issue or PR), share them with the human directly (e.g. in chat).

This exception applies only when the tool's output pins down the exact remediation with no choice among alternatives left to the agent (for example, several packages could resolve the same advisory, or the fix could be a version bump or a package swap): any such choice remains a discretionary package decision, not a tool mandate, and the full approval-and-wait process above still applies.

## Registry Lookup

Before searching for, adding or updating a package, check which registry is actually configured: `npm config get registry`. Use that registry for lookups rather than assuming the public npm registry, since it may point at a private feed, proxy, or mirror.

## Running npm Commands (MANDATORY)

- Run every npm command as one plain command. When `package-lock.json` is not at the repo root, add `--prefix <dir>`, where `<dir>` is the relative path inside the repo holding it (e.g. `src`).
- Run `npm ci`, `npm install` and `npm test` with the tool's `run_in_background`, never in the foreground and never wrapped in a shell `timeout` command, then wait for the harness's background-task completion notification and read their output. Never report or hand back while one is still running, and the main session of an unattended run must not end its turn until it has finished (it can wait with `cfwf-task-wait --output <file> --timeout 570`, as its own Bash call with the Bash tool's `timeout` set to 600000, repeated while it exits 4). Judge pass or fail only by the exit code that notification reports (0 is a pass, anything else a failure), never by matching text the command prints, and never use the `Monitor` tool or a poll loop to wait for it, because a poll condition that can never be met loops for ever and blocks the session. Never stop such a command part-way: only the main session stops a command, and only once it has overrun the 30-minute deadline.
- Run only one long-running command at a time (`pre-commit`, `pre-commit-check`, `npm test`, `npm ci`, `npm install` or `bun test`, plus any other build, test or lint run started with `run_in_background`, plus every job started through a `build-dotnet` MCP tool, plus every git MCP call that runs the repository's hooks: `mcp__git__commit`, `mcp__git__amend_message`, `mcp__git__push`, `mcp__git__rebase_on_main` and `mcp__git__rebase_continue`): wait for the first command's completion notification before starting the next, because two at once can use most of a small host's memory and get the whole session killed.
- Never use a `--prefix` outside the allowed directories: the `enforce-allowed-dirs` hook blocks it.
- When a `package.json` has no `package-lock.json` beside it, run no npm command for that folder; follow Missing Lockfile below instead.

## Installing Dependencies (MANDATORY)

- This covers installing from an existing lockfile; regenerating or updating `package-lock.json` follows [Fixed Package Versions](#fixed-package-versions), and a `package.json` with no lockfile follows [Missing Lockfile](#missing-lockfile-mandatory).
- Install with exactly `npm ci --ignore-scripts`, plus `--prefix` where [Running npm Commands](#running-npm-commands-mandatory) requires it.
- Never install without `--ignore-scripts`, and never run `npm rebuild`: CI installs without scripts too, so builds must not depend on them.
- When `node_modules` is missing (it is absent at the start of every session), run `npm ci --ignore-scripts` before committing: the lint and test pre-commit hooks load packages from it and fail without it.

## Missing Lockfile (MANDATORY)

- When a `package.json` has no `package-lock.json` in the same folder (for example the first package in a new folder), do not run `npm install` or `npm ci`, do not create a lockfile with `--package-lock-only` or any other command, and do not run npm from the repo root as a workaround: `npm ci` needs an existing lockfile, a generated one would be unreviewed, and a root run leaves a stray `package.json`, `package-lock.json` or `node_modules` at the repo root.
- Stop, post a comment naming the folder that lacks a lockfile, add the `Blocked` label with `mcp__cfwf__issue_block` or `mcp__cfwf__pr_block` as the Blocked Label workflow describes, and ask the human to create and commit the lockfile manually.

## General Package Rules

- Use only secure package versions.
- Avoid deprecated or obsolete packages and language features; if unavoidable, add a comment explaining why and when it can be removed.
- Prefer the standard library; where insufficient, use well-known actively-maintained third-party libraries.
- If you find hand-rolled code duplicating standard-library or trusted-third-party functionality, raise a GitHub issue; do not modify it inline. Before creating that issue, search existing issues, both open and closed, for the same topic and do not create a duplicate; add the `Blocked` label immediately after creating it, unless a human explicitly asked you to raise it (then ask for the priority label and apply it) or the issue is raised by the dependency security detection rule (e.g. flagged during `npm install` or from a Dependabot advisory), in which case use only the labels that rule specifies.
- Every issue raised, including those under Dependency Vulnerability Warnings below, must be added to the "Workflow" GitHub project linked to the repository, immediately after creation.
- Create an issue raised for later work (one you are not starting in this session) with no assignee, and assign it only when work on it starts.

## Dependency Vulnerability Warnings

After any push, if the remote reports vulnerabilities:

- Check for open Dependabot PRs covering them (`mcp__cfwf__pr_list` with `repo` and `labels` `["dependencies"]`, which lists only the open PRs carrying the `dependencies` label), and for the advisories themselves (`mcp__cfwf__repo_advisories` with `repo`).
- If none exist, read the repository's Dependabot alerts with `mcp__cfwf__repo_dependabot_alerts` and for any manually fixable advisory create a GitHub issue labelled `Security` and `AI-Work`, naming the package, severity and fix steps.

## Fixed Package Versions

- Always use **exact (pinned) version numbers** in `package.json`, no `^` or `~` prefixes.
- New packages must be added with `npm install --save-exact --ignore-scripts` (or `npm install -E --ignore-scripts`) to avoid range specifiers.
- Dev dependencies must also use exact versions: `npm install --save-dev --save-exact --ignore-scripts`.
- When a `package-lock.json` already exists, regenerate it with `npm install --package-lock-only --ignore-scripts`.
- Do not use `*`, `latest`, or any semver range expressions.
- Updates to existing packages must be **explicit and intentional**: specify the target version directly rather than relying on range resolution.
- When updating a package, update only that package (and its required peer dependencies); do not allow transitive upgrades to pull in unreviewed version changes.
- To move a transitive dependency (one not listed in `package.json`, for example for a security fix) to a newer version, run exactly `npm update <package> --package-lock-only --ignore-scripts`, plus `--prefix` after the subcommand where the Running npm Commands rules require it, then check `package-lock.json` resolves the intended version. Never hand-edit `package-lock.json`: the integrity hash can only come from the registry.

## Property-Based and Fuzz Testing (MANDATORY)

Example-based tests only check the inputs their author thought of. Generated inputs find the boundary values, encodings and malformed shapes nobody listed, which is where parsing and validation bugs, and the security bugs that follow from them, hide. Cover input-handling code with generated-input tests: property-based tests first, and coverage-guided fuzzing to catch what they miss. Adding either package as a dev dependency follows the New Package Approval rule above.

### Fuzz Testing Policy

- **What to cover:** code that accepts input from outside the process (parsers, deserialisers, decoders, validators, protocol and message handlers, file format readers and command-line argument handling), and pure functions with a rule that holds for every input (a round trip, an invariant, idempotence, or agreement with a simpler reference implementation). Code whose only behaviour is calling infrastructure (a database, a network service) is out of scope.
- **Property-based tests are the preferred form.** Put them in the normal unit test project, so the normal unit test run runs them, coverage counts them and a failure fails the build like any other test. State each property as a rule checked against the result by an independent oracle (a round trip, an invariant or a reference model), because a property that works out its expected value with the code under test is a tautology, an unfalsifiable test. Generate the whole documented input domain, boundaries included (empty, `null` where the type allows it, minimum and maximum values, whitespace, non-ASCII text and maximum lengths), and test the rejection of invalid input with a generator of its own. Build generators from the framework's combinators so the framework can shrink a failing input, and avoid filters that throw most generated values away. Use a fixed iteration count, never a time-based run. Let a failure report its seed and shrunk counterexample, and never catch or rewrap the framework's failure. Never commit a fixed seed to make a property pass; a fixed seed belongs only in a regression test.
- **Coverage-guided fuzzing** catches what property-based tests cannot reach: code that reads complex structured or binary input, or code where a property-based finding suggests more remain. Keep the harness apart from the unit tests, so the normal unit test run never runs it and coverage is never measured from it. Time-box every run to at most 60 seconds per target locally and at most 10 minutes per target in CI, and never start an unbounded run. A fuzz run never gates merge: it is never a required check and its result never blocks a PR. Commit a small seed corpus of valid inputs beside the harness, never the corpus a run grows or its crash files, because a crash input reaches the repository only inside the regression test written for it. Run a harness locally only when the work adds or changes it or the code it targets, or the work item asks for a run.
- **Findings become regression tests.** Every failure a property-based test or a fuzz run finds becomes a deterministic test before it is fixed:
  - **P1.** Reproduce the failure from its seed or crash input.
  - **P2.** Write an example-based regression test in the normal unit test project using the shrunk or minimised input, and check that it fails.
  - **P3.** Fix the code so the regression test and the property pass, then search the whole repository for other occurrences of the same construct, as for any bug.
  - **P4.** Never make a finding go away by narrowing the generator or skipping the input, unless the input is outside the documented domain; then correct the generator and say why in the commit message.
- A crash or hang on untrusted input is a security bug.

### Property-Based Tests with fast-check

- Write properties with `fc.assert(fc.property(<arbitraries>, <predicate>))` inside the normal test files, so the normal test run runs them.
- Keep the default 100 runs or set an explicit `numRuns`; never a time-based limit.
- A failure prints the shrunk counterexample and an object such as `{ seed: -1819918769, path: "0:1:3", endOnFailure: true }`. Pass that object as the second argument to `fc.assert` to replay the failure while fixing it, then remove it.
- Pin the shrunk counterexample as an example-based regression test, or add it to the property's `examples` option, which runs the listed inputs on every run. Each entry in `examples` is the tuple of the property's arguments, so a one-argument property takes `[["input"]]`.

```js
import fc from "fast-check";
import { test } from "vitest";

test("decode reverses encode", () => {
    fc.assert(fc.property(fc.string(), (text) => decode(encode(text)) === text));
});
```

### Coverage-Guided Fuzzing with Jazzer.js

- Put each harness in a `fuzz/` folder that the test runner's file pattern does not match, exporting `fuzz(data)` where `data` is a `Buffer`.
- `@jazzer.js/core` ships prebuilt native binaries and needs no install script, so it installs with `npm ci --ignore-scripts` like every other package. Its binaries cover Linux, macOS and Windows on x64, and Linux and macOS on arm64; it does not run on other platforms.
- Run a harness with its time box, keeping crash files out of the working directory: `npx jazzer fuzz/parser.fuzz.js fuzz/corpus/parser -- -max_total_time=60 -artifact_prefix=fuzz/artifacts/`. The CI job uses `-max_total_time=600`.
- Reproduce a crash by passing its file in place of the corpus: `npx jazzer fuzz/parser.fuzz.js fuzz/artifacts/crash-<hash>`.
- Add `fuzz/artifacts/` and any folder a run grows its corpus into to `.gitignore`.

```js
const { parse, ParseError } = require("../src/parser");

module.exports.fuzz = function (data) {
    try {
        parse(data.toString("utf8"));
    } catch (error) {
        if (!(error instanceof ParseError)) {
            throw error;
        }
    }
};
```

Catch only the documented rejection (`ParseError` here); any other exception, a hang or a crash is a finding.

## Mutation Testing (MANDATORY)

Line coverage shows that a test ran a line, not that any test would notice the line changing. A mutation testing tool makes small changes (mutants) to the production code and runs the unit tests against each one. A mutant the tests detect is killed; a mutant every test still passes against has survived, and marks behaviour no test checks. Adding `@stryker-mutator/core` and the runner plugin for the repository's test runner (for example `@stryker-mutator/vitest-runner`) as dev dependencies follows the New Package Approval rule above. The commands and options below are guidance: check them against the StrykerJS version the repository pins.

### Mutation Testing Policy

- Mutate production code only, never test code, generated code, fuzz harnesses or benchmarks, and run only the unit tests against each mutant: never integration, benchmark or fuzz tests.
- Time-box every run to at most 15 minutes per language locally; a run still going after that is stopped. A run is a long-running command: start it in the background and wait for it. A run that reaches its limit before it finishes is incomplete: report any survivors it already reported as findings, but never record its score.
- A run needs a passing unit test suite first; a failing test makes every mutant look killed, so the run is void until the tests pass.
- A language whose repository does not yet reference its mutation tool is not run: say so in the report and propose the tool rather than install it.
- Each surviving mutant in the change is a finding:
  - **P1.** Add a test, or strengthen an existing test's assertions, so the test fails against the mutant and passes against the original code. The test checks behaviour through the code under test, never the mutated expression's text.
  - **P2.** If no input can tell the mutant from the original, the mutated code is redundant or dead: remove or simplify it rather than writing a test for it.
  - **P3.** Never suppress, ignore or exclude a surviving mutant without a recorded reason: an exclusion in the tool's configuration or an inline suppression carries a comment saying why the mutant cannot be killed (for example, an equivalent mutant that only changes logging text), and the commit message repeats it.
- A surviving mutant in code the change did not touch, including unchanged lines of a changed file, is a pre-existing bug, as is a fuzz or property-based finding in code outside the current change. Never fix it silently or drop it. The role that finds it lists it in its hand-off report, each role that receives the list carries it unchanged, and the Orchestrator collects every list, searches open and closed issues for each bug and presents the option to fix it to the human. If the human declines, or the run is unattended, make sure an open issue exists and do not fix it; an unattended run also notes it on the PR. The exception is a pre-existing bug that causes the current CI failure, or that stops the current change passing its build or tests, including one the change's new code merely exposes: it is in scope and is fixed as part of the current work.
- The whole-repo mutation score is ratcheted: it must be at least the score in the Mutation section of `COVERAGE.md` on `origin/main`, where the score is killed mutants divided by killed plus surviving mutants, with timed-out mutants counted as killed, rounded to one decimal place. A missing section or row means a baseline of 0.0%. Only a whole-repo run counts: the diff-only run on a work item reports surviving mutants as findings, never a score for the ratchet. An incomplete run leaves the language unmeasured.

### StrykerJS

- Use StrykerJS, configured in a `stryker.config.mjs` at the package root and run with `npx stryker run`.
- Set `mutate` to the production source only, excluding test files, `fuzz/` harnesses and generated code, so the policy's scope holds on every run.
- On a work item, mutate only the changed files: pass the production files `mcp__git__diff` with `base: main` lists as a comma-separated `--mutate` argument. Keep `incremental: true` as well, so a rerun on the same branch reuses the results for mutants whose code and tests have not changed. The scheduled full run uses the configured `mutate` patterns.
- Add the incremental file (`reports/stryker-incremental.json` by default) and the `reports/` folder the reporters write to `.gitignore`.
- Read the mutation score and the surviving mutants from the JSON or HTML report; the console summary omits each survivor's replacement.
- Suppress a mutant that cannot be killed only with a `// Stryker disable next-line <mutator>: <reason>` comment giving the reason, as the policy for surviving mutants requires.

```js
/** @type {import("@stryker-mutator/api/core").PartialStrykerOptions} */
export default {
    incremental: true,
    // Sort order: the include pattern first, because exclusions apply to it, then exclusions alphabetical, ascending, case-insensitive
    mutate: ["src/**/*.ts", "!src/**/*.generated.ts", "!src/**/*.test.ts"],
    // Sort order: alphabetical, ascending, case-insensitive
    reporters: ["html", "json", "progress"],
    testRunner: "vitest",
    thresholds: { break: 0, high: 80, low: 60 },
};
```

`break` stays at 0, because the score is gated by the mutation score ratchet, not by a fixed threshold in the tool.

## Resolving Version Conflicts During Merge or Rebase

When a merge or rebase produces conflicting versions of the same package, action, or runtime (both branches changed the version), in `package.json`, in GitHub Actions `uses:` version pins, or in Node.js versions (`.nvmrc`, `engines`, `setup-node` versions):

Resolve each conflicting entry individually; never take a whole file wholesale from one side.

- **P1.** Take the **latest** of the candidate versions.
- **P2.** **Stable-over-pre-release exception**: if one candidate is a stable (release) version and the other is a pre-release (alpha/beta/rc/preview/dev build, etc.), take the stable candidate even if the pre-release has a nominally higher version number. Only take a pre-release if every candidate is a pre-release, in which case take the latest of them.
- **P3.** **Security exception**: if the latest candidate is known to be less secure than another candidate (e.g. it has a published security advisory that the other does not), take the most recent candidate that is not affected.
- **P4.** Never resolve by downgrading below every candidate, and never invent a version that appears on neither side.
- **P5.** Do not hand-merge `package-lock.json`; resolve `package.json` first, then regenerate the lock file with the package manager.
- **P6.** After the merge or rebase completes, run the build and tests. If the chosen version broke the build (API changes, removed features), fix the breakage on the same branch as part of the merge work; do not downgrade to avoid the fix.

### No Confirmation Needed When the Algorithm Resolves the Conflict

P1 to P5 above are a complete, deterministic algorithm: for every conflicting entry there is exactly one correct resolution (the latest candidate, the stable candidate, or the security-exception candidate). Apply it and continue; do not stop a merge or rebase to ask for confirmation on a conflict this algorithm resolves unambiguously, and do not post a PR/issue comment asking someone to confirm the choice.

Only stop and ask when a conflict genuinely falls outside the algorithm, for example:

- The same package is bumped to two different, unrelated versions on both sides and there is no clear "latest" (e.g. divergent major versions).
- A security trade-off with no candidate that is both latest and unaffected.

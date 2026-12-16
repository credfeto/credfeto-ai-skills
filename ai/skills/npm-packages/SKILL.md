---
name: credfeto-npm-packages
description: Manage npm/JavaScript/TypeScript packages safely: require human approval after a security review for new third-party packages, pin package versions exactly, install with npm ci --ignore-scripts, run npm commands in the permitted plain form, write property-based tests with fast-check and fuzz harnesses with Jazzer.js, configure StrykerJS mutation testing, and resolve version conflicts during a merge or rebase. Use whenever adding, updating, installing, or reviewing npm packages or entries in package.json, running npm commands, writing fast-check or Jazzer.js tests, configuring or running StrykerJS, or resolving package-lock.json conflicts during a merge or rebase.
---

# NPM Package Version Management

## New Package Approval (MANDATORY)

Adding any package **not** published by `credfeto` or `funfair-tech` (i.e. not a `Credfeto.*`/`FunFair.*` package, or the equivalent recognised first-party namespace in the npm ecosystem) is prohibited without explicit human approval after a full security review. This applies regardless of how small, trivial, or transitive the package seems, and regardless of how urgently it's needed. Exception: a package a pre-commit component tool's own output (e.g. `npm audit`) demands as the specific fix for its failure; see [Conflict Resolution](#conflict-resolution-pre-commitcomponent-tool-mandated-package-changes-mandatory) below. Before requesting approval, review:

- **Provenance**: the source repository and publisher/maintainer identity, confirming the registry listing genuinely matches the claimed upstream project (guard against typosquatting and dependency confusion).
- **Known vulnerabilities**: published advisories/CVEs for the exact proposed version and its transitive dependencies.
- **Maintenance health**: last release date, responsiveness to security issues, whether the project is archived or unmaintained.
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
- Run `npm ci` and `npm install` with the tool's `run_in_background`, then wait for the harness's background-task completion notification and read their output. Judge pass or fail only by the exit code that notification reports (0 is a pass, anything else a failure), never by matching text the command prints, and never use the `Monitor` tool or a poll loop to wait for it, because a poll condition that can never be met loops for ever and blocks the session. Never stop such a command part-way: only the main session stops a command, and only once it has overrun the 30-minute deadline.
- Run only one long-running command at a time (`pre-commit`, `pre-commit-check`, `npm test`, `npm ci`, `npm install` or `bun test`, plus any other build, test or lint run started with `run_in_background`, plus every git MCP call that runs the repository's hooks: `mcp__git__commit`, `mcp__git__amend_message`, `mcp__git__push`, `mcp__git__rebase_on_main` and `mcp__git__rebase_continue`): wait for the first command's completion notification before starting the next, because two at once can use most of a small host's memory and get the whole session killed.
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

This section gives the JavaScript and TypeScript tools for the fuzz testing policy, which sets what to cover, the time boxes, and how findings become regression tests. Adding either package as a dev dependency follows the New Package Approval rule above.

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

This section gives the JavaScript and TypeScript tool for the mutation testing policy, which sets the scope, the time box, and how surviving mutants are handled. Adding `@stryker-mutator/core` and the runner plugin for the repository's test runner (for example `@stryker-mutator/vitest-runner`) as dev dependencies follows the New Package Approval rule above. The commands and options below are guidance: check them against the StrykerJS version the repository pins.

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

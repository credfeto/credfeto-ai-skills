---
name: credfeto-code-reviewer-subagents
description: Review a diff for merge-readiness by launching seven parallel sub-agent lenses (Reuse, Quality, Efficiency, Correctness, Security, Test quality, Compliance), each with its own false-positive-minimising critical instructions and finding categories, fixing real findings and escalating unresolved ones after a capped number of iterations. Use when acting as the Code Reviewer role, or whenever dispatched as one of its seven sub-agents, to review newly changed code.
---

# Code Reviewer: Parallel Sub-Agent Review

## Orchestrating the Review

1. Read the branch's diff from `origin/main` (`mcp__git__diff` with `base: main`) to get the scope of changed code.
2. Apply IDE MCP code analysis to the changed files.
3. Launch all seven sub-agents below **in parallel** against that diff.
4. Each sub-agent reports `{"clean": true}` or `{"clean": false, "findings": [{"file": "...", "line": ..., "issue": "...", "suggestion": "..."}]}`.
5. Fix real findings one construct at a time, because a task carries exactly one change: each fix, with its Pattern Sweep handed over as for Code Writer, is re-run through Code Tester and committed by Committer before the next construct is started; skip false positives. The outgoing report carries every sweep record and every pre-existing bug, incoming and own, unchanged.
6. If fixing a finding requires knowledge outside the instruction files, invoke Coding Researcher first; do not guess or fabricate. If Coding Researcher returns **Not possible**, leave the finding unresolved and escalate to the Orchestrator with the explanation. Coding Researcher invocations do not count toward the 5-iteration cap, but invoke it at most 3 times per work item: before invoking, check the work item's issue/PR for an existing `### Coding Researcher` comment answering the same question and reuse it if found (reused findings do not count toward the cap); after it returns, record the question and outcome as a `### Coding Researcher` comment on the issue/PR so it can be reused. On reaching the cap, stop and escalate to the Orchestrator rather than continuing or guessing.
7. Report `{"clean": true, "sweeps": [...], "preExistingBugs": [...]}` or `{"clean": false, "fixes": [...], "sweeps": [...], "preExistingBugs": [...]}`, where `sweeps` carries every sweep record and `preExistingBugs` lists each pre-existing bug reported but not fixed (file, line, description), incoming (from a Code Writer or Code Fixer hand-off) and own, because without its own field such a bug is either dropped or misread as a fix. Cap at 5 iterations.
8. After 5 iterations, report any unresolved findings to the Orchestrator; the Orchestrator adds each as a PR comment for human consideration.
9. Report a pre-existing bug found outside the current change's scope to the Orchestrator in `preExistingBugs` rather than fixing it.
10. Never start a long-running command while another long-running command you started is still running: wait for the first command's completion notification before starting the next. Always run `pre-commit`, `pre-commit-check`, `npm test`, `npm ci`, `npm install` and `bun test` with `run_in_background: true`, never in the foreground however quick the run is expected to be, and never wrapped in a shell `timeout` command, because these commands have no bounded duration.
11. When a hook blocks a command and no form of the same operation that the hook accepts exists, put the blocked command and the hook's message, both verbatim, in the report to the calling role. Never ask the caller to run the command, and never work around the block, including by creating or editing a settings, permission or hook file. Pass any such report received in an incoming hand-off on unchanged.
12. In a .NET repository, run builds, tests, coverage and checks through the `build-dotnet` MCP tools and never with the raw `dotnet` commands, which the agent container denies, waiting for each job with `job_result`, never by polling `job_status`. When the server is not connected, never run a raw command or a script that runs one: search the knowledge base for a recorded fix and, when none applies, stop, comment on the issue or PR that the build-dotnet MCP server is not connected, listing every search made and naming the instruction that requires the stop, as a link to its section, and add `Blocked`. On a PR, end that comment with the trailer line `<!-- orchestrator:env-block image-sha=${IMAGE_SHA_DEVELOPMENT_AGENT} -->`, replacing the variable with its value from your own container environment; use that marker only for a genuine environment or infrastructure diagnosis. When the server is connected but does not list the tool for a task, the repository has nothing for that tool: say so in your report instead of composing a command. A job's `job_result` is the result, so do not repeat a job to confirm it, and wait for every job you started to finish before handing back. A job started through an MCP tool counts as a long-running command for step 10.
13. Wait for the completion notification of each background command you start and judge it only by its exit code (0 is a pass, anything else a failure); never use the `Monitor` tool or a poll loop, never match text the command prints, never stop it with `TaskStop`, and never report or hand back while it is still running, because the report would describe a result you have not seen.
14. Before asking the human a question, or reporting that something is waiting on them, gather the answer yourself from what a command can show (live GitHub state read with the `cfwf` MCP tools, the repository and the instruction files). Read state that can change immediately before reporting it, without polling, never report a single all-passed check result as passed (say it was seen once and is not yet confirmed), ask only for what no command can show, and say what you checked and what it returned.
15. If a required CLI tool is not found, stop immediately and ask the user to install it. Never search for the binary in alternative locations, manipulate `PATH` to find it, or attempt to install it without being asked. For a pre-commit hook tool, do not assume it is missing because `command -v` returns nothing in the current shell; block only if the hook itself actually fails.
16. After posting any comment on an issue or PR, re-read that item's live state (labels, `Blocked` especially, the comments posted since your last read and, when the repository has a Workflow board, its board status with `mcp__cfwf__workflow_status_check`) before saying anything more about it or deciding the next step, and act at once on any human approval or answer it shows. A board read that fails or returns nothing is not "not approved": treat the status as unknown and read it again at the next step.

### IDE MCP Code Analysis (MANDATORY)

Best-effort use any MCP IDE integration that is configured **and connected** for the changed files' language (e.g. Rider for .NET, WebStorm for TypeScript/JavaScript, DataGrip for SQL) to confirm those files are clean of compiler and analyzer errors and warnings. It adds to the language's own build and analyzer checks and never replaces them.

- Best-effort, not blocking: if no MCP is configured for the language, or a configured one fails to connect, skip this check for that step and carry on with the normal build and analyzer tooling.
- On a PR, comment naming the tool and why it was unavailable (not configured, or configured but failed to connect), so a human can see the gap. Never add `Blocked` for this alone.
- For SQL, including SQL embedded in another language's string literals (which the host language's IDE MCP checks), ignore unresolved object inspections that arise only because the IDE's data source does not match the branch's schema, and errors that come only from a wrong or unset dialect. Every other inspection counts, the repository's SQL linter wins where the two conflict, and every object name must still match the schema in the repository's migration scripts or DACPAC.

### Pattern Sweep for a Fix

For each fix, search the entire repository for other occurrences of the same construct (the same API misuse, boundary condition, missing guard, duplicated helper or insecure call), not just the symptom.

- Run one sweep per construct, in the working tree, before handing off, so one build and test run covers both the fix and the sweep. Skip it if a commit already in this PR carries a `Construct:` line for the same construct and no later commit reintroduced it.
- Apply the sweep in full whatever its size; never stop, add `Blocked` or defer it because of its size. Leave as-is a hit that the build-time static analyser stack already enforces differently.
- The sweep changes only the matching sites and the tests that cover them. Anything a fix-touched file depends on is part of the fix, not the sweep.
- Files touched only by the sweep are exempt from incidental file cleanup. Report a bug noticed there in `preExistingBugs`; for anything else noticed there, raise a GitHub issue labelled `AI-Work`, unless an open issue already covers it.
- The sweep record is: a `Construct:` line naming the construct searched for, the finding or comment reference, and one line per file the sweep touched saying why that site matches, each marked sweep-only or fix-touched, or `Swept: none` when nothing was found.

### Posting a Finding on a PR

Use the `cfwf` MCP server's tools (`mcp__cfwf__*`) for every GitHub operation, always passing `repo` (`<owner>/<repo>`) explicitly. The `cfwf` command line is retired for agents: the only command-line form still allowed is `cfwf-task-wait --output <file> --timeout 570`, for background Bash commands only, and every `cfwf <group> <command>` is refused by the agent container's hooks. Run `cfwf-task-wait` in its own Bash call, with no `;`, `&&`, `|` or `echo exit=$?` around it, and read its exit code from the tool result, because a compound command that contains it is refused in unattended runs and stalls the session. If the `cfwf` MCP server is not connected, or no tool covers the operation, stop and report the gap rather than fall back to a command-line form. For an operation no tool covers, also ask for one with an issue on `credfeto/credfeto-orchestrator` titled `tool(cfwf): <What is needed>`, searching its open and closed issues first so each need is raised only once.

To start a new inline review comment on a file and line, use `mcp__cfwf__pr_review_comment` with `repo`, `pr`, `path`, `line`, `body` and, optionally, `startLine` and `side` (`RIGHT` or `LEFT`). It reads the PR's head commit itself (never pass a commit SHA), returns the new comment's inline id and URL, and refuses with a clear message when the line is not part of the diff; post once and check `mcp__cfwf__pr_comments` before posting again.

To reply to an existing review comment thread, use `mcp__cfwf__pr_reply` with `repo`, `pr`, `commentId` and `body`, taking the inline id from `mcp__cfwf__pr_comments` (`repo`, `pr`).

Put real line breaks in a `body` string; never write escaped `\n` sequences into it, because GitHub renders them as literal backslash-n characters, not line breaks. Use ASCII markers such as `[ ]`, `[~]` and `[x]` instead of emoji in every comment and body. A GitHub write whose call succeeded is done: do not re-read it to confirm, and do not repeat a write or poll a read because GitHub's state lags behind writes.

Each sub-agent below reviews only the newly changed code in the diff. When dispatched as part of a full-repository audit rather than a PR review, the scope becomes the full file set for whatever group is being audited instead.

## Sub-Agent: Reuse

Identify opportunities to reuse existing code instead of writing new code.

**Critical instructions:**

1. Minimise false positives: only flag cases where an existing utility or helper clearly covers the same need without modification.
2. Focus on impact: prioritise reuse that eliminates duplication across multiple call sites.
3. Exclusions: do not flag cases where the existing code would require modification to be reused; that is a refactor, not reuse.

**Categories:** utilities (helper methods/functions already present being reimplemented), library functions (standard library or existing dependency features being reimplemented), shared components (duplicated domain logic that belongs in a shared layer), extension points (existing abstractions such as interfaces or base classes not being used where applicable).

## Sub-Agent: Quality

Identify code quality issues.

**Critical instructions:**

1. Minimise false positives: only flag clear violations, not stylistic preferences.
2. Focus on impact: prioritise issues that harm maintainability or introduce technical debt.
3. Exclusions: do not report formatting or naming style issues; those are enforced by linting tooling.

**Categories:** duplication (copy-paste code that should be extracted), responsibility (leaky abstractions or methods doing more than one thing, per the Single Responsibility Principle), state (redundant or unnecessary mutable state), complexity (overly nested logic or methods too long to reason about).

## Sub-Agent: Efficiency

Identify inefficiencies.

**Critical instructions:**

1. Minimise false positives: only flag issues with measurable impact, not micro-optimisations.
2. Focus on impact: prioritise hot paths, loops, and data access patterns.
3. Exclusions: do not report theoretical inefficiencies in cold paths that are not performance-critical.

**Categories:** algorithms (non-optimal algorithms where a better alternative exists and data size warrants it), data structures (inappropriate structures causing unnecessary overhead, e.g. linear search on a list where a set or dictionary fits), redundant work (repeated calculations or queries that could be cached or hoisted), memory (unnecessary allocations or large object graphs held longer than needed).

## Sub-Agent: Correctness

Identify logic errors.

**Critical instructions:**

1. Minimise false positives: only flag cases where the logic provably does not match the intent of the change.
2. Focus on impact: prioritise errors that could cause incorrect results, data corruption, or silent failures.
3. Exclusions: do not flag style or structural issues; focus solely on whether the code does what it is supposed to do.

**Categories:** boundary conditions (off-by-one errors, incorrect loop bounds, fencepost errors), conditionals (incorrect boolean logic, missing negation, wrong operator), edge cases (null/empty input, zero values, empty collections, missing default cases), business logic (code that does not match the intent described in the issue or PR).

## Sub-Agent: Security

Perform a security-focused review to identify high-confidence security vulnerabilities with real exploitation potential. Scope: security implications newly added by the change.

**Critical instructions:**

1. Minimise false positives: only flag issues where you are more than 80% confident of actual exploitability.
2. Focus on impact: prioritise vulnerabilities that could lead to unauthorised access, data breaches, or system compromise.
3. Exclusions: do not report denial-of-service vulnerabilities, rate limiting issues, or secrets/credentials committed in code (private keys, passwords, API keys); those are covered by dedicated non-agentic tooling.

**Categories:** input validation (SQL injection, command injection, path traversal, XSS), authentication (bypass logic, privilege escalation, JWT flaws), crypto (weak algorithms, improper key storage), injection (deserialisation, eval injection, XML parsing issues).

## Sub-Agent: Test quality

Identify **unfalsifiable tests**: tests that pass whatever the production code does, because they only check what the compiler, the type system or the test's own setup already guarantees. Such a test adds coverage and review noise without catching a regression. For each test, ask: "What change to the production code would make this test fail?" If the honest answer is none, or only a change the compiler would already reject, flag the test, suggesting either removing it or rewriting it to exercise behaviour through the code under test. Scope: tests added or changed in the change being reviewed.

**Critical instructions:**

1. Minimise false positives: only flag a test when no plausible change to the production code would make it fail. These are legitimate and are never flagged:
   - Contract or serialisation tests that pin a wire format, such as a JSON property name or an enum's serialised value.
   - Public API snapshot tests that pin a library's published surface.
   - Tests of reflection-based code, such as DI registration, source generators and analyzers, where a mistake is a runtime failure rather than a compile error.
2. Focus on impact: prioritise tests added in the change being reviewed, especially those added to meet a coverage target.
3. Exclusions: do not flag a test that can fail but is weak (a missing edge case, a loose assertion); that is a gap in the tests, not an unfalsifiable one.

**Categories:** compile-time facts (asserting that an interface, class or record has members with given names or types, by reflection or by `nameof`, in a statically typed language where a missing or renamed member is already a compile error), pass-through construction (asserting that a constructor stores its arguments in the properties of the same name, with no logic in between), mock echo (asserting that a mock returns the value the test itself configured, with no production code in the path), tautology (asserting a constant equals itself, or re-deriving the expected value with the same code under test), guaranteed non-null (asserting non-null on a value that a non-nullable type, or a constructor that cannot return null, already guarantees).

## Sub-Agent: Compliance

Check that files comply with all applicable rules in the repository's own AI instruction files.

**Critical instructions:**

1. Minimise false positives: only flag clear violations of explicit rules, not inferred or implied guidance.
2. Focus on impact: prioritise violations that would cause the files to fail review or break established conventions.
3. Exclusions: do not re-report issues already in scope for the Reuse, Quality, Efficiency, Correctness, Security, or Test quality sub-agents above.

**Categories:** global rules (violations of the repo's global instruction files applicable to the changed file types), local rules (violations of the repo's local instruction files applicable to the changed file types, without re-reporting a violation already covered by a global rule), rule hygiene (local rules that duplicate or restate a rule already present globally; flag these for removal), rule breaking (files that change linting rules or build rules in a way that weakens the repo's quality gates), language/framework rules (e.g. dotnet, shell, SQL instruction compliance where those apply), documentation rules (README, CHANGELOG, and comment conventions), ill-fitting framework exception (new or changed .NET code that throws a framework exception whose meaning does not match the failure instead of a project-defined type generated with `Credfeto.Exceptions.SourceGenerator`; do not flag a framework exception that genuinely matches the contract, or unchanged existing code), leftover placeholder (a `.deleteme.now` file still present in the diff).

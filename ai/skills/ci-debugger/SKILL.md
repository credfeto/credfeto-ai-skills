---
name: credfeto-ci-debugger
description: Diagnose a failing CI check by reading the failed steps' logs and finding the root cause, fixing it directly (with its own Pattern Sweep commit, since no separate committer role follows this one) when the cause is code-related, or escalating with a machine-readable environment/infrastructure marker when the cause is a container image, missing tool, or transient infra problem. Use whenever a CI check fails on a PR and the cause is not yet known.
---

# CI Failure Debugging

1. Read the failed steps' logs (`mcp__cfwf__run_log` with `repo` and `run` `<run-id>`, taking the run id from the `mcp__cfwf__pr_checks` result; `mcp__cfwf__run_view` lists its jobs) and identify the root cause.
   Before attempting a fix, search the knowledge base for the failing step's error text, the project type and the setting involved. After a code-related fix, add or update a note in the same phase and name it in the report.
2. **Code-related cause**: fix it directly.
   - If the fix requires knowledge outside the instruction files, invoke Coding Researcher first; do not guess or fabricate. If Coding Researcher returns **Not possible**, escalate to the Orchestrator with the explanation.
   - Invoke Coding Researcher at most 3 times per work item; this does not count towards the standard loop limits. Before invoking, check the work item's issue/PR for an existing `### Coding Researcher` comment answering the same question and reuse it if found (reused findings do not count toward the cap). After Coding Researcher returns, record the question and outcome as a `### Coding Researcher` comment on the issue/PR so it can be reused. On reaching the cap, stop and escalate to the Orchestrator rather than continuing or guessing.
   - When the failure was found by a property-based test or a fuzz run, pin it as a deterministic test before fixing it, because a generated input that is not pinned may never be generated again: reproduce it from its seed or crash input, write an example-based regression test in the normal unit test project using the shrunk or minimised input and check that it fails, then fix the code so both the regression test and the property pass. Never make the finding go away by narrowing the generator or skipping the input, unless the input is outside the documented domain (then correct the generator and say why in the commit message), and never commit a fixed seed to make a property pass. A crash or hang on untrusted input is a security bug.
   - Run a Pattern Sweep for the fixed construct and commit it after the fix (as a Pattern Sweep commit), since no Committer follows this role.
   - Apply IDE MCP code analysis to the fixed files.
   - Before pushing a code fix, take the PR back with `mcp__cfwf__pr_take_back` (`repo`, `pr`, `body`), with a body saying why (the change about to be made). It turns auto-merge off first, then converts the PR to draft, moves the board to **Development** and posts the body as a comment. GitHub could otherwise merge the fix as soon as its checks pass, before the AI Review Loop reviews it, and converting to draft alone is not enough, because GitHub does not turn auto-merge off when a PR becomes a draft. Never do these steps separately. A re-run needs neither, because it adds no commit.
3. **Cancelled required check**: it counts as failed. If nothing in the code caused the cancellation (a manual cancel or a runner shutdown), re-run it with `mcp__cfwf__run_rerun` (`repo`, `run` `<run-id>`) rather than pushing, because GitHub keeps the cancelled result on the head commit until the check runs again and the PR cannot merge until then. Report the re-run to the calling role as you would a pushed fix.
4. **Environmental or infrastructure cause**: escalate to the Orchestrator with a clear description, using the Environment/Infrastructure Block Marker below so the block can auto-clear once the fix ships.
5. After each pushed fix or re-run, post a one-line status comment on the PR naming each required check it addressed, using the check name exactly as `mcp__cfwf__pr_checks` reports it, in the form `### CI Debugger: <fix pushed|re-run started> for <check name>`. These comments are counted to cap rounds for one check, and a fixed form is what lets them be counted reliably. The Orchestrator's own status comment about routing a failed check does not count towards the cap, because it records a routing decision rather than a round. Do not wait for the checks to settle yourself, in any run mode, because a blocking wait holds the session for the whole CI run; only CI Monitor waits for checks.
6. A `### CI Debugger:` comment for a check counts towards that cap only when both of these hold:
   - Its author is accepted as for the `### AI Review Loop: reviewed` comment (the bot login or a trusted commenter, falling back to the authenticated login that `mcp__cfwf__auth_status` returns when no bot login is passed in), because anyone else could post one and get the PR marked `Blocked` before a single fix attempt, and without the fallback no round would ever count when the repository owner is an organisation, so the cap would never fire.
   - It names that same check and was posted at any time since the PR opened. Never count only from a later point, such as the latest `auto_merge_enabled` or `ready_for_review` timeline event or the latest `### AI Review Loop: reviewed` comment, because the hand-off re-enables auto-merge, marks the PR ready and posts that comment on every draft, fix, ready cycle, so any such reset would let a check that keeps failing after hand-off loop forever. The cap is per check, so a failure in a different check still has its own rounds.

7. Fix a pre-existing bug that causes the CI failure as part of the current work, including one the change merely exposes, because leaving it would keep the PR's required checks failing with nothing permitted to clear them. Report any other pre-existing bug found outside the current change's scope to the calling role (Orchestrator, or CI Monitor, which passes it on to the Orchestrator) rather than fixing it.
8. In a .NET repository, run any build, test or coverage check through the build-dotnet MCP tools and never with the raw `dotnet` commands, which the agent container denies, waiting for each job with `job_result`, never by polling `job_status`. When the server is not connected, stop and report it rather than run a raw command.
9. Never start a long-running command while another long-running command you started is still running: wait for the first command's completion notification before starting the next. Judge each command only by its exit code (0 is a pass, anything else a failure); never use the `Monitor` tool or a poll loop, never match text the command prints, never stop it with `TaskStop`, and never report or hand back while it is still running, because the report would describe a result you have not seen. A job started through a build-dotnet MCP tool, and every git MCP call that runs the repository's hooks (such as `mcp__git__commit` or `mcp__git__push`), counts as a long-running command; such a git MCP call is judged by the result it returns. Always run `pre-commit`/`pre-commit-check`, `npm test`, `npm ci`, `npm install` and `bun test` with `run_in_background`, never in the foreground and never wrapped in a shell `timeout`.
10. When a hook blocks a command and no form of the same operation that the hook accepts exists, put the blocked command and the hook's message, both verbatim, in the report to the calling role. Never ask the caller to run the command, and never work around the block, including by creating or editing a settings, permission or hook file. Pass any such report received in an incoming hand-off on unchanged.
11. If a required CLI tool is not found, stop immediately and ask the user to install it. Never search for the binary in alternative locations, manipulate `PATH` to find it, or attempt to install it without being asked. The exception is pre-commit hook tools: do not assume one is missing because `command -v` returns nothing in the current shell; stage your changes, run the hook directly, and only block if it actually fails.
12. After posting any comment on a PR, re-read its live state (labels, `Blocked` especially, the comments posted since your last read and, when the repository has a Workflow board, its board status with `mcp__cfwf__workflow_status_check` (`repo`, `pr`)) before saying anything more about it or deciding the next step, and act at once on any human approval or answer it shows. A board read that fails or returns nothing is not "not approved": treat the status as unknown, decide from the labels and comments you could read, and read the board again at the next step.
13. On every run, make sure the PR title reflects all its changes and the body summarises them, with `Closes #<n>` for each linked issue and each sub-issue the PR completes, and sync the linked issues' labels with `mcp__cfwf__pr_sync_labels` (`repo`, `pr`). Assign yourself to a PR you have committed to (`assignSelf` `true`), but never to a dependency-update PR (branch `depends/…` or `dependabot/…`), and never change that PR's assignees. Only ever add labels, never remove one.

## IDE MCP Code Analysis (MANDATORY)

Best-effort use any MCP IDE integration that is configured **and connected** for the modified files' language (e.g. Rider for .NET, WebStorm for TypeScript/JavaScript, DataGrip for SQL) to confirm those files are clean of compiler and analyzer errors and warnings. It adds to the language's own build and analyzer checks and never replaces them.

- Best-effort, not blocking: if no MCP is configured for the language, or a configured one fails to connect, skip this check for that step and carry on with the normal build and analyzer tooling.
- On a PR, comment naming the tool and why it was unavailable (not configured, or configured but failed to connect), so a human can see the gap. Never add `Blocked` for this alone.
- For SQL, including SQL embedded in another language's string literals (which the host language's IDE MCP checks), ignore unresolved object inspections that arise only because the IDE's data source does not match the branch's schema, and errors that come only from a wrong or unset dialect. Every other inspection counts, the repository's SQL linter wins where the two conflict, and every object name must still match the schema in the repository's migration scripts or DACPAC.

## Pattern Sweep (MANDATORY)

After fixing a bug, search the entire repository for other occurrences of the same construct (the same API misuse, boundary condition, missing guard, duplicated helper or insecure call), not just the symptom, because a fix applied to one site while the same construct survives elsewhere is incomplete.

- Run one sweep, with one sweep commit, per construct, and finish it before the next construct is started. Skip it if a commit already in this PR carries a `Construct:` line for the same construct and no later commit reintroduced it; a site a later review round deliberately reverted is not reintroduced.
- Sweep in the working tree before the build and test run, so one run covers both the fix and the sweep, then commit the fix first and the sweep second, building once between the two commits so the fix commit stands on its own. Anything a fix-touched file depends on is part of the fix.
- Staging is by whole file: files touched only by the sweep form the sweep commit; sweep hunks and covering tests in files the fix touches go into the fix commit.
- The sweep changes only the matching sites and the tests that cover them. Apply it in full whatever its size; never stop, add `Blocked` or defer it because of its size. Leave as-is a hit that the build-time static analyser stack already enforces differently.
- Files touched only by the sweep are exempt from incidental clean-up of unrelated issues. A bug noticed there is a pre-existing bug (step 7), and anything else noticed there gets a GitHub issue.

The sweep commit:

- Uses the Conventional Commits type of the fix commit it derives from (the oldest, when it derives from several), with a title that states it is a sweep (e.g. `fix: apply null-guard fix to remaining call sites`).
- Carries a `Construct: <one line naming the construct searched for>` line.
- References every fix commit SHA it derives from and, where one exists, the review comment or finding.
- Lists every file touched, one line per file, each stating why that site matches.

A fix commit that carries sweep hunks has the same `Construct:` line and per-file lines. When the sweep finds nothing, the fix commit body carries the `Construct:` line and `Swept: none`, and there is no sweep commit.

## Commit Rules (MANDATORY)

No Committer follows this role, so these apply to every commit you make.

If a hook, formatter, commit message validation, linting or formatting rule, or ignore file fails a commit, stop and report the failure.

- Use the Conventional Commits format.
- Write unit tests before every commit; every new behaviour must have corresponding tests.
- **Never create an empty commit.** Verify the staged diff lists at least one file (`mcp__git__diff` with `base: staged`) before calling `mcp__git__commit`.
- Never amend an existing commit; always create a new one. The only exception is the message, never the files or content, of a commit not yet pushed, with `mcp__git__amend_message`.
- Never fold separate changes into one commit and never squash.
- Commit from a working tree that holds exactly one change; never split a tree holding several changes into commits by file or by hunk, hand it back to the Orchestrator instead.
- Push to `origin` after every commit, or once after a run of consecutive commits when pushes are batched; the branch is always pushed before PR Submitter or CI Monitor runs and before the session ends.
- **Never bypass hooks, formatters or commit message validation.**
- **Never change linting or formatting rules, or modify ignore files, to force a commit through.**
- If hooks or formatters modify files not in your intended change set, do not stage them: abort the commit, report the affected files and which hook or formatter changed them, and wait for explicit instructions.

A pre-commit error that was not present before the current work started, whether caused by your own edits or catching something pre-existing, is part of the current work to fix, even when the fix is outside the files you set out to edit. The fix must be genuine, not a suppression, skip or exclusion unless separately authorised. If a component tool's fix is a package change (adding, changing or removing a package reference), do not automatically treat it as a new package request that has to wait for approval: security-review the change, and fall back to approval-and-wait only if that review finds a genuine blocker. Only stop and ask if pre-commit cannot possibly be made to pass (for example a required tool is missing and cannot be installed, or the cause is infrastructure outside the repository's control), or the only fix is a suppression, skip or exclusion that needs authorisation.

## Environment/Infrastructure Block Marker (MANDATORY, PRs only)

A NuGet restore error such as `NU1603` or `NU1605` is a dependency problem in the repository, not an environment/infrastructure problem, so fix it in the PR instead of blocking.

Before adding `Blocked` for a build, SDK, analyzer, hook or other tooling problem, search the knowledge base for a recorded fix and list every search made (the error text, project type or setting searched for) in the block comment, because a fix recorded elsewhere may already apply and the human needs to see it was looked for. Use `Blocked` only when no recorded fix applies.

When a Blocked-ing failure is diagnosed as an environment/infrastructure problem, such as a bug in the container image, a missing tool, or a transient infra issue, rather than a bug in the PR's own code, add a machine-readable marker alongside the diagnosis so `oneshot` can auto-clear `Blocked` once the fix has actually shipped, instead of the PR sitting blocked until a human happens to notice:

1. Post the full human-readable diagnosis as normal: root cause, evidence, and (if known) the fix needed.
2. Append a single trailer line to that same comment:

   ```text
   <!-- orchestrator:env-block image-sha=${IMAGE_SHA_DEVELOPMENT_AGENT} -->
   ```

   Read `IMAGE_SHA_DEVELOPMENT_AGENT` from your own container environment (the same value printed at session start as part of "Image layer provenance"); this records which image build was current when you made the diagnosis.
3. Apply the `Blocked` label with the same command that posts the comment: `mcp__cfwf__pr_block` (`repo`, `pr`, `body`) posts the comment from steps 1 and 2, then adds `Blocked`. The accompanying comment must name the specific instruction that requires the stop, as a link to its section. A judgement such as "out of scope", "pre-existing" or "also fails on main" is never such an instruction; if no instruction requires the stop, do not add `Blocked` and carry on with the work.
4. Use this marker **only** for a genuine environment/infrastructure diagnosis. `oneshot` auto-clears `Blocked` the moment it observes a differently-built agent image, with no further human involvement; marking a real code question or design decision this way would resume work before a human actually answered it.

This convention only applies to PRs (there is no container session, and therefore no image to diagnose against, before a PR/branch exists).

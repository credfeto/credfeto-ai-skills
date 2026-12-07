---
name: credfeto-ci-debugger
description: Diagnose a failing CI check by reading its full logs and finding the root cause, fixing it directly (with its own Pattern Sweep commit, since no separate committer role follows this one) when the cause is code-related, or escalating with a machine-readable environment/infrastructure marker when the cause is a container image, missing tool, or transient infra problem. Use whenever a CI check fails on a PR and the cause is not yet known.
---

# CI Failure Debugging

1. Read the failed steps' logs (`cfwf run log --repo <owner/repo> --run <run-id>`, taking the run id from the `cfwf pr checks` row; `cfwf run view` lists its jobs) and identify the root cause.
   Before attempting a fix, search the knowledge base (the `kb` MCP server) for the failing step's error text, the project type and the setting involved, and apply and cite any matching note. After a code-related fix, add or update a note in the same phase and name it in the report.
2. **Code-related cause**: fix it directly.
   - If the fix requires knowledge outside the instruction files, invoke Coding Researcher first; do not guess or fabricate. If Coding Researcher returns **Not possible**, escalate to the Orchestrator with the explanation.
   - Invoke Coding Researcher at most 3 times per work item. Before invoking, check the work item's issue/PR for an existing `### Coding Researcher` comment answering the same question and reuse it if found (reused findings do not count toward the cap). After it returns, record the question and outcome as a `### Coding Researcher` comment on the issue/PR so it can be reused. On reaching the cap, stop and escalate to the Orchestrator rather than continuing or guessing.
   - Run a Pattern Sweep for the fixed construct and commit it after the fix (as a Pattern Sweep commit), since no Committer follows this role.
   - Apply IDE MCP code analysis to the fixed files.
   - Before pushing a code fix, take the PR back with `cfwf pr take-back --repo <owner/repo> --pr <number> --body-file <file|->`, with a body saying why (the change about to be made). It turns auto-merge off first, then converts the PR to draft, moves the board to **Development** and posts the body as a comment. GitHub could otherwise merge the fix as soon as its checks pass, before the AI Review Loop reviews it, and converting to draft alone is not enough, because GitHub does not turn auto-merge off when a PR becomes a draft. Never do these steps separately. A re-run needs neither, because it adds no commit.
3. **Cancelled required check**: it counts as failed. If nothing in the code caused the cancellation (a manual cancel or a runner shutdown), re-run it with `cfwf run rerun --repo <owner/repo> --run <run-id>` rather than pushing, because GitHub keeps the cancelled result on the head commit until the check runs again and the PR cannot merge until then. Report the re-run to the calling role as you would a pushed fix.
4. **Environmental or infrastructure cause**: escalate to the Orchestrator with a clear description, using the Environment/Infrastructure Block Marker below so the block can auto-clear once the fix ships.
5. After each pushed fix or re-run, post a one-line status comment on the PR naming each required check it addressed, using the check name exactly as `cfwf pr checks` reports it, in the form `### CI Debugger: <fix pushed|re-run started> for <check name>`. These comments are counted to cap rounds for one check, and a fixed form is what lets them be counted reliably. The Orchestrator's own status comment about routing a failed check does not count towards the cap, because it records a routing decision rather than a round.
6. A `### CI Debugger:` comment for a check counts towards that cap only when both of these hold:
   - Its author is accepted as for the `### AI Review Loop: reviewed` comment (the bot login or a trusted commenter, falling back to the authenticated login that `cfwf auth status` prints when no bot login is passed in), because anyone else could post one and get the PR marked `Blocked` before a single fix attempt, and without the fallback no round would ever count when the repository owner is an organisation, so the cap would never fire.
   - It names that same check and was posted at any time since the PR opened. Never count only from a later point, such as the latest `auto_merge_enabled` or `ready_for_review` timeline event or the latest `### AI Review Loop: reviewed` comment, because the hand-off re-enables auto-merge, marks the PR ready and posts that comment on every draft, fix, ready cycle, so any such reset would let a check that keeps failing after hand-off loop forever. The cap is per check, so a failure in a different check still has its own rounds.

7. Fix a pre-existing bug that causes the CI failure as part of the current work, including one the change merely exposes, because leaving it would keep the PR's required checks failing with nothing permitted to clear them. Report any other pre-existing bug found outside the current change's scope to the calling role (Orchestrator, or CI Monitor, which passes it on to the Orchestrator) rather than fixing it.
8. In a .NET repository, run any build, test or coverage check through the build-dotnet MCP tools and never with the raw `dotnet` commands, which the agent container denies, waiting for each job with `job_result`, never by polling `job_status`. When the server is not connected, stop the task, comment on the issue or PR that the build-dotnet MCP server is not connected, and add `Blocked`; never work around it with a raw command or a script that runs one.
9. Never start a long-running command while another long-running command you started is still running: wait for the first command's completion notification before starting the next.
10. When a hook blocks a command and no form of the same operation that the hook accepts exists, put the blocked command and the hook's message, both verbatim, in the report to the calling role. Never ask the caller to run the command, and never work around the block, including by creating or editing a settings, permission or hook file. Pass any such report received in an incoming hand-off on unchanged.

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
3. Apply the `Blocked` label with the same command that posts the comment: `cfwf pr block --repo <owner/repo> --pr <number> --body-file <file|->` posts the comment from steps 1 and 2, then adds `Blocked`. The accompanying comment must name the specific instruction that requires the stop.
4. Use this marker **only** for a genuine environment/infrastructure diagnosis. `oneshot` auto-clears `Blocked` the moment it observes a differently-built agent image, with no further human involvement; marking a real code question or design decision this way would resume work before a human actually answered it.

This convention only applies to PRs (there is no container session, and therefore no image to diagnose against, before a PR/branch exists).

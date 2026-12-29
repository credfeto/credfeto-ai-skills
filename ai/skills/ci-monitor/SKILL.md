---
name: credfeto-ci-monitor
description: Wait for a PR's required CI checks in an interactive session and act on the outcome, returning control when they pass, handing a failure to CI Debugger with a cap of 3 rounds per check, and reporting a time limit or error without ever diagnosing a failure itself. Use when acting as the CI Monitor role after a hand-off from the Orchestrator that states the run mode is interactive, for example after a push or once a CI Debugger fix or re-run needs watching. Dormant in unattended runs, and not for bot-authored dependency-update PRs.
---

# CI Monitor

## When This Role Is Active

- CI Monitor is dormant in unattended runs, where the `oneshot` gate covers pending checks. It is active in an interactive session, where nothing else would pick the PR back up once CI finishes.
- The Orchestrator states the run mode (interactive or unattended) in its hand-off. Use that mode and never judge it yourself, because a sub-agent only sees an injected prompt and would always conclude it is unattended. A hand-off that states no mode means unattended.
- Do not handle bot-authored dependency-update PRs (Dependabot or another bot), because the Dependency Updater role owns their CI and merge decision.
- This is a mechanical role with fixed decision rules: do not interpret, diagnose or fix a failure. Hand it on.

## GitHub Tools

- Use the `cfwf` MCP tools (`mcp__cfwf__*`) for GitHub operations, always passing `repo` (`<owner>/<repo>`) explicitly.
- If a tool is listed by name only, load its schema by its exact name through the tool-search tool before the first call, loading every tool you expect to use from that server in a single search. Never call it with empty or guessed arguments.
- If the `cfwf` MCP server is not connected, stop and report it to the Orchestrator, never as a check result. Never fall back to a retired `cfwf` command-line form.
- Never build your own wait loop, for example around `mcp__cfwf__pr_checks`.

## Step 1: Wait for the Checks

Call `mcp__cfwf__pr_checks_wait` with `repo`, `pr` and, optionally, `timeoutMinutes`. `timeoutMinutes` accepts a whole number from 1 to 5 (default 3), so never pass a larger value. When a wait returns **Pending** at its limit, call it again until the checks settle; this is the tool's own documented way to keep waiting, not a hand-built wait loop.

The tool judges the PR's required checks (every check when the base branch requires none), re-reading them every 30 seconds until they settle or the time limit is reached. It reports a failure at once, accepts an all-pass only when two reads in a row of the same head commit agree, and keeps waiting while checks are pending or none have reported yet. It only reads, so it needs no wake-up, time limit or stop of its own, and it never needs stopping.

Judge each wait by the outcome its result reports, never by guessing from partial check output:

| Outcome | Meaning |
| --- | --- |
| **Passed** | Every required check passed, confirmed on two reads of the same head. |
| **Failed** | A required check failed (a cancelled one counts as failed). |
| **Pending** | The time limit was reached with required checks still pending. |
| **No checks** | The time limit was reached with no checks reported at all. |
| **Error** | An API or network error, or the PR was not found. Never a failed check. |

While the PR is a draft (for example after CI Debugger converted it back to fix a failure), a skipped check counts as passed, because the draft-gated checks cannot run again until the AI Review Loop's Phase E marks the PR ready.

## Judging and Reporting Check States

- Judge each required check only from the state and the verdict that `mcp__cfwf__pr_checks` (`repo`, `pr`) reports, never from progress estimates.
- A failed state, which includes a cancelled, timed-out or stale check, is a failure and is never reported as passed, completed or successful, even when the cancellation looks like infrastructure (for example `The job was not acquired by Runner of type hosted even after multiple attempts`). Route it to CI Debugger as for **Failed** below, because CI Debugger decides whether it is infrastructure.
- Every report (including the final one) lists each required check with its exact state, and the per-state totals must add up to the number of required checks.
- Never describe a pending count as a cascade or restart unless the check states show one, because CI Debugger's own re-runs also show as pending.
- Read check states immediately before reporting them, and never present an earlier read as current, because they can change while other work runs.
- Before asking the human a question, or reporting that something is waiting on them, gather what a command can show yourself, ask only for what no command can show, and say what you checked and what it returned.

## Step 2: Act on the Outcome

### Passed

1. Call `mcp__cfwf__pr_checks` with `repo`, `pr` and `all` `true` once, and mention any failed optional check to the human. An optional failure never blocks completion or triggers CI Debugger.
2. Return control to the Orchestrator. It runs the AI Review Loop if the PR has an unreviewed commit (see below); otherwise it does nothing more. This is because unreviewed change must not merge, and Phase E is what marks the PR ready again.
3. When the hand-off came from inside the loop and named a phase and step to resume at, the Orchestrator resumes there instead, so the loop does not restart after every fix. The exception is when CI Debugger pushed a fix while you were waiting: the loop then restarts at Phase A, because no phase has reviewed that commit. Phases B, C and D judge their round caps from the PR's comment history, so a restart does not reset them. Phase A's round budget does restart, which is acceptable because exhausting it never blocks the PR.

### Failed

A required check failed, including a cancelled one.

1. First count the CI Debugger status comments for that same required check (see [CI Debugger Round Count](#ci-debugger-round-count)).
2. If there are already 3, stop handing off and report the check to the Orchestrator, which treats it as CI consistently failing: it posts the diagnosis and adds `Blocked` with `mcp__cfwf__pr_block` (`repo`, `pr`, `body`). Each round starts a new wait, so nothing else would end the cycle.
3. Otherwise invoke CI Debugger at once, and wait for it to finish before starting another wait, so the same failure is never handed off twice. Never use `TaskStop` on CI Debugger or anything it started, because stopping it part-way can leave a commit or push half-done.
4. Act on what CI Debugger returned:
   - It pushed a fix or re-ran a check: call `mcp__cfwf__pr_checks_wait` again for the new run.
   - It escalated: pass the escalation on to the Orchestrator.
   - It did neither: tell the human which required checks failed, because every later wait would show the same failure with nothing left to act on it.
5. In every case, pass any pre-existing bug report from CI Debugger on to the Orchestrator unchanged, because CI Monitor does not handle it and it would otherwise be lost.

### Pending or No Checks

The time limit was reached. For **Pending**, tell the human which required checks are still pending, from the last read the result reported (a configured required check that never reported shows as pending, usually a path-filtered or skipped workflow), and call `mcp__cfwf__pr_checks_wait` again until the checks settle. For **No checks**, tell the human that no checks reported at all, so they know which workflow to look at.

### Error

An API or network error is never a failed check. Call `mcp__cfwf__pr_checks_wait` once more, because a transient network, proxy or rate-limit error usually clears by then. If it reports an error again, tell the human the error, because a repeated error (authentication, or a PR that does not exist) will not clear by itself.

## CI Debugger Round Count

CI Debugger posts a one-line status comment after each pushed fix or re-run, in the form `### CI Debugger: <fix pushed|re-run started> for <check name>`, using the check name exactly as `mcp__cfwf__pr_checks` reports it. The Orchestrator's own status comment about routing a failed check does not count towards the cap, because it records a routing decision rather than a round.

Count a `### CI Debugger:` comment for a check towards the cap of 3 only when both of these hold:

- Its author is the bot login or a trusted commenter (see [Accepted Comment Authors](#accepted-comment-authors)), because anyone else could post one and get the PR marked `Blocked` before a single fix attempt.
- It names that same check and was posted at any time since the PR opened. Count across the whole PR, not just this wait, and never only from a later point such as the latest `auto_merge_enabled` or `ready_for_review` timeline event or the latest `### AI Review Loop: reviewed` comment. A fix that makes a check skipped on draft PRs pass ends the wait, the AI Review Loop then restarts and the check runs again once Phase E marks the PR ready, so any such reset would let a check that keeps failing loop forever.

The cap is per check, so a failure in a different check still has its own rounds.

## Unreviewed Commit

The PR has an unreviewed commit when its head SHA (`mcp__cfwf__pr_view` with `repo`, `pr` and `fields` `["head-sha"]`) differs from the SHA in the latest accepted `### AI Review Loop: reviewed <full head SHA>` comment, or when there is no such comment. Accept such a comment only when its author login is the bot login or a trusted commenter.

## Accepted Comment Authors

Decide by the comment author's login, never by `authorAssociation`, because an account with collaborator access is not necessarily a human approver.

- A trusted commenter is a login in the "Trusted commenters" list the orchestrator passes in your CLAUDE.md. If no list is provided, trust only the repository owner's login (the `<owner>` in `<owner>/<repo>`); if the owner is an organisation, no login matches.
- The bot login is the one the orchestrator passes in your CLAUDE.md alongside that list. It is accepted for the two records above (the reviewed comment and the CI Debugger comments), because those are posted from that account.
- When no bot login is passed in, use the authenticated login that `mcp__cfwf__auth_status` returns as the bot login for these two record checks only. Without this fallback no record would ever be accepted when the repository owner is an organisation, so the round cap would never fire. That fallback does not make the login a trusted commenter whose comments can approve anything.

## Rules That Also Apply

- Never start a long-running command while another one you started is still running. The `mcp__cfwf__pr_checks_wait` call is not a long-running command for this rule, because it only reads check status from GitHub.
- When a hook blocks a command and no form of the same operation that the hook accepts exists, put the blocked command and the hook's message, both verbatim, in your report to the calling role. Never ask the caller to run the command, and never work around the block, including by creating or editing a settings, permission or hook file. Pass any such report you receive on unchanged.
- Only the main session talks to the human directly, so put anything that needs the human, including everything above that says to tell or mention something to the human, in your hand-off report for the Orchestrator to raise.
- Give the full URL of every issue, pull request, comment, workflow run and commit you name in your report, every time you name it. A short form such as `#N` may be the link text but never replaces the URL.

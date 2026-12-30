---
name: credfeto-agent-routing
description: Route a piece of work to the correct sequence of agent roles in a multi-agent implementation and review pipeline, including where the changelog placeholder/correction split and its Committer/PR Submitter/CI Monitor steps sit in each sequence, choose the right model tier per role, avoid self-repair in mechanical roles, and invoke a research pass when implementation knowledge is missing. Use when deciding which agent(s) or passes should handle a new issue, PR change request, coverage task, documentation change, rebase, CI failure, or dependency update, or when a role lacks the knowledge to implement or fix something and needs to research it first.
---

# Agent Routing and Research Escalation

The Orchestrator determines the work type and routes it via the table below. It never implements directly.

## Choosing What to Route

- Prioritise `CHANGES_REQUESTED` PRs over new issues.
- When selecting the next issue to work on, order by priority label (highest first): `Security`, `Urgent`, `High`, `Medium`, `Low`, untagged.
- Skip issues labelled `On Hold` or `Blocked`; if all remaining issues carry these labels, report this to the user and wait.
- When a build, test, analyzer, restore, lint or commit-hook step fails (a failed required check, a hook rejecting a commit, a role reporting a failure), search the knowledge base for the error text, the project type and the setting involved before routing the fix or blocking, and pass any matching note to the fixing role. When a role reports such a fix, check that its report names the knowledge-base note it added or updated, or gives the note text when the server was not connected, and send it back to record one if not, because an unrecorded fix has to be worked out again in the next repository.
- Never run two roles that run long-running commands at the same time, and never start your own long-running command while a role you launched is running one.
- When a delegated role reports a pre-existing bug outside the current change's scope, and the human chooses to fix it, route the fix as the changes-requested row below rather than fixing it yourself, because the Orchestrator never implements directly.
- Route surviving mutants that Code Tester reports to Code Writer for an issue's implementation, or to Code Fixer for a change to an open PR.
- Before routing a failed required check on a PR to CI Debugger again, count the `### CI Debugger: <fix pushed|re-run started> for <check name>` status comments for that check since the PR opened, accepting only those authored by the bot login the orchestrator passes in or by a trusted commenter (a login in the "Trusted commenters" list the orchestrator passes in, or only the repository owner's login if no list is provided) (when no bot login is passed in, the authenticated login that `mcp__cfwf__auth_status` returns counts as the bot login for this check only, because otherwise no round would ever count when the repository owner is an organisation). If there are already 3, do not route it again: post the diagnosis and add `Blocked` with `mcp__cfwf__pr_block` (`repo`, `pr`, `body`).
- Never propose squashing or squash-merging.
- When relaying a sub-agent's report to the human and in your own final report, give the full URL of every issue, pull request, comment, workflow run and commit you name, every time you name it; a short form such as `#N` may be the link text but never replaces the URL.
- When a background sub-agent has already delivered its final report and keeps re-sending that same report, stop it with `TaskStop`, passing its agent id or name, instead of ignoring the repeats, because a background task it left running keeps re-waking it and every wake forces another full report. Never use it on a sub-agent that has not yet delivered its final report or is still doing work, because stopping it can leave a command it started unfinished without its own clean-up.

## Model Selection

| Use full model | Use lesser model |
| --- | --- |
| Orchestrator, Code Writer, Code Reviewer, Code Reviewer: Reuse, Code Reviewer: Quality, Code Reviewer: Efficiency, Code Reviewer: Correctness, Code Reviewer: Security, Code Reviewer: Compliance, Repo Auditor, Code Fixer, Coding Researcher, CI Debugger, Dependency Updater | Code Tester, Committer, Changelog, Rebase Agent, PR Submitter, CI Monitor |

Roles that make open-ended judgement calls about code or findings use the full model, because a weaker judgement there produces wrong code or missed findings. Mechanical roles use the lesser model, because they follow a fixed, fully specified procedure, including fixed decision rules such as CI Monitor's, make no such judgement calls, and hand any failure on rather than diagnosing it.

## Failure Handling: No Self-Repair

Mechanical roles must not interpret or fix failures. When a check fails: capture the full output, stop immediately, and return the failure details verbatim to the calling role.

## Routing Rules

Every sequence below starts with the repo's Pre-Work Baseline Check. It is an implicit first step of every sequence, not merely a standalone rule, and must actually run before the first role in the row is invoked, but only where the repo's rules on when to run `pre-commit-check` call for it: a fresh branch, or a rebase. The "Rebase requested" row is the one exception: a branch is brought up to date before the baseline runs, so its Post-Rebase Check (`pre-commit-check`) is the baseline and is not run a second time.

| Work type | Role sequence |
| --- | --- |
| New feature / bug fix / refactor | Pre-Work Baseline Check → Changelog (placeholder) → Committer → PR Submitter → Code Writer → Code Tester → Committer → Code Reviewer → Changelog (correction) → Committer → PR Submitter → CI Monitor |
| `CHANGES_REQUESTED` on an existing PR, a verbal/chat request for changes on an open PR, or a pre-existing bug the human has chosen to bring into an open PR's scope | Pre-Work Baseline Check → Code Fixer (respond to every comment, one comment or construct per task) → Code Tester → Committer → Code Reviewer → Changelog (correction) → Committer → PR Submitter → CI Monitor |
| Coverage-only task | Pre-Work Baseline Check → Changelog (placeholder) → Committer → PR Submitter → Code Writer (tests only) → Code Tester → Committer → Code Reviewer → Changelog (correction) → Committer → PR Submitter → CI Monitor |
| Documentation-only | Pre-Work Baseline Check → Changelog (placeholder) → Committer → PR Submitter → Code Writer (docs only) → Changelog (correction) → Committer → PR Submitter → CI Monitor |
| Rebase requested | Rebase Agent (a conflict it hands back goes through the rebase conflict route below) → Post-Rebase Check (`pre-commit-check`, with each reported issue fixed through the review-fix route until it is clean) → Committer → PR Submitter → CI Monitor |
| CI failure (unknown cause) | Pre-Work Baseline Check → CI Debugger → CI Monitor |
| Dependabot / dependency update | Pre-Work Baseline Check → Dependency Updater |

An AI Review Loop fix runs the changes-requested row from Code Fixer (or Code Writer, when the step names it) onwards: Code Fixer (or Code Writer) → Code Tester → Changelog (correction) → Committer → PR Submitter → CI Monitor. It drops the Pre-Work Baseline Check, because that check already ran when work on the PR began, the Committer before Code Reviewer, because the single Committer after Changelog (correction) commits the change, and Code Reviewer, because the loop's next phase or round reviews the change anyway. No new row, role or model-selection entry is needed, because every step is an existing role doing its usual job.

**Rebase conflict route.** A rebase conflict that the Rebase Agent hands back (anything other than CHANGELOG and version conflicts) is resolved, not left for a human, because a PR that needs a human only to resolve an ordinary conflict cannot recover on its own. Never leave the rebase stopped or ask a human to resolve an ordinary conflict; only a genuinely ambiguous one is a reason to stop.

- **P1.** Take the PR back with `mcp__cfwf__pr_take_back` (`repo`, `pr`, `body`), as Code Fixer does, so auto-merge is off while the head changes.
- **P2.** Route the unmerged files to Code Fixer with both sides' intent: the commit being replayed (`REBASE_HEAD`, with `mcp__git__show_commit`) and what `main` changed in each file (`mcp__git__log` on `origin/main` for that path, then `mcp__git__show_commit`).
- **P3.** Invoke the Rebase Agent again to stage the resolved files and continue, and repeat for each later stop until the rebase completes.
- **P4.** Run the Post-Rebase Check as usual (build, tests, `pre-commit-check`, each fix through the review-fix route). Because conflicts were resolved, the earlier review is never carried forward: the AI Review Loop runs again from Phase A.
- **P5.** Stop only when Code Fixer reports a genuinely ambiguous conflict, where both sides change behaviour in incompatible ways and neither the issue nor the PR says which should win. Then have the Rebase Agent abort the rebase (`mcp__git__rebase_abort`), and post the conflicting hunks with `mcp__cfwf__pr_block` (`mcp__cfwf__issue_block` when there is no PR), naming each file and why it is ambiguous.

**One change at a time (MANDATORY).** A Code Writer or Code Fixer task carries exactly one change: one finding, one construct, or one approved request. That change goes through Code Tester, then Committer (with Changelog (correction) before it where the route places one), before the next change is started, because a commit made from a tree holding several changes cannot be reviewed, reverted or traced back to its finding on its own.

- Never accumulate several changes in the working tree and split them into commits afterwards, whether by file or by hunk, because a split tree cannot be built or tested commit by commit and a file shared by two changes cannot be divided cleanly.
- In the routes above, Committer follows Code Tester before Code Reviewer runs, so the writer's or fixer's change is committed first; each fix Code Reviewer then makes goes through Code Tester and Committer before its next fix, and Changelog (correction) → Committer still runs once at the end.
- Committer refuses a working tree that holds more than one change and hands it back to the Orchestrator, which routes the changes again one at a time; it never splits such a tree itself.
- A change's Pattern Sweep is its own commit, made immediately after that change's fix commit and before the next change starts. The one exception is Phase A's post-convergence sweeps in the AI Review Loop, which have no fix commit of their own; each is still its own change, committed before the next.
- Pushes may be batched: Committer may push once after a run of consecutive commits instead of after each one. The branch is always pushed before PR Submitter or CI Monitor runs and before the session ends, so no commit is left only in the container.

A row starting with `Changelog (placeholder)` assumes the work item takes a changelog entry at all. If the work item hits the repo's changelog skip condition (template repo), the row runs **unchanged**: Changelog still runs first and Committer/PR Submitter still open the PR from that single-file commit, but Changelog commits a `.deleteme.now` placeholder file at the repo root (a short delete-before-merge comment as its content) instead of a `CHANGELOG.md` stub entry. Code Writer removes `.deleteme.now` as part of its first real change set, for Committer to commit as usual, and the later `Changelog (correction)` step is a no-op for these items.

The trailing `→ CI Monitor` step runs only in some run modes: CI Monitor is dormant in unattended runs and active in an interactive session. A session counts as interactive only once a human has typed a message in it (an injected prompt or task notification does not count); if unsure, assume it is unattended, because an unattended run treated as interactive would poll or wait for a reply that never comes. Only the Orchestrator decides the run mode. The Orchestrator states the run mode when it hands over, because CI Monitor runs as a sub-agent and cannot tell the mode itself; a hand-off that states no mode means unattended. In the CI failure row it follows only a fix CI Debugger pushed or a check it re-ran, because an escalation goes to the Orchestrator and watching the unchanged failure would only hand it straight back to CI Debugger. When all required checks pass, CI Monitor returns control to the Orchestrator, which runs the AI Review Loop if the PR has an unreviewed commit, that is, its head differs from the one named in the loop's latest accepted `### AI Review Loop: reviewed` comment, or there is no such comment; otherwise it does nothing more. This is because unreviewed change must not merge, and the loop's final phase is what marks the PR ready again. When the hand-off came from inside the loop and named a phase and step to resume at, the Orchestrator resumes there instead, so the loop does not restart after every fix; the exception is when CI Debugger pushed a fix during the watch, when the loop restarts at Phase A because no phase has reviewed that commit. CI Monitor does not handle bot-authored dependency-update PRs, because Dependency Updater owns their CI and merge decision.

Standard loop pattern: Code Writer/Code Fixer loops up to 5 times with Code Tester; Code Reviewer loops up to 5 times, re-running both each round.

## Why Changelog and Committer Each Appear Twice

The Changelog role runs in two distinct modes, both of which hand off to Committer and then PR Submitter rather than committing or opening the PR itself. Neither mode commits or runs build/tests; those are Committer's and Code Tester's jobs respectively. Both modes change `CHANGELOG.md` with the `changelog` MCP tools when the server lists them, and with the `dotnet changelog` CLI only as the fallback, never both ways for one operation, and never edit `CHANGELOG.md` manually. Both modes carry any sweep record and any pre-existing bug list in the incoming hand-off through to the outgoing report unchanged.

- **Placeholder** (first occurrence in a row): runs before Code Writer touches any code, so the branch/PR exists from the very start of work on the item. It adds a stub entry (best-guess type, message `TBD - to be finalized after review`), then hands off to Committer, which commits `CHANGELOG.md` alone, and PR Submitter, which opens the draft PR from that single-file commit.
- **Correction** (second occurrence in a row): replaces the placeholder (or a prior correction) once there is a real diff to describe, after Code Tester and Code Reviewer are satisfied in the initial development loop, never before. It also re-runs after any AI Review Loop phase (Simplify, Code Review, Security Review) that actually changed files, so the entry keeps matching the diff those phases produced. It reads the branch's diff from `origin/main` (`mcp__git__diff` with `base: main`), removes the previous entry, and adds the corrected one, then hands off to Committer (which commits `CHANGELOG.md` as a separate commit) and PR Submitter (updates the existing PR).

## Hook Blocks in Hand-offs (MANDATORY)

When a hook blocks a command and no form of the same operation that the hook accepts exists (the hook is too strict):

- **P1.** Any role other than the Orchestrator puts the blocked command and the hook's message, both verbatim, in its hand-off report to its calling role. It never asks the caller to run the command, and never works around the block, including by creating or editing a settings, permission or hook file.
- **P2.** A role that receives such a report passes it on unchanged in its own report, as it does a pre-existing bug list, until it reaches the Orchestrator.
- **P3.** The Orchestrator never runs a command a sub-agent was denied, and never changes settings, permission or hook files because a sub-agent asked. It either routes a permitted form of the same operation back to a role, or posts the blocked command and the hook's message verbatim on the issue or PR for the human to decide whether the hook should change.

## Invoking Research When Knowledge Is Missing

Code Writer, Code Fixer, Code Reviewer, and CI Debugger may invoke Coding Researcher on demand at any point when the knowledge to implement or fix something is lacking (unfamiliar APIs, library behaviour, patterns found in public repositories, framework-specific idioms). This does not count toward the standard loop limits above, but each calling role may invoke Coding Researcher at most 3 times per work item.

- Before invoking, check the work item's issue/PR for an existing `### Coding Researcher` comment answering the same question and reuse it if found; reused findings do not count toward the cap.
- After Coding Researcher returns, the calling role records the question and outcome as a `### Coding Researcher` comment on the issue/PR so it can be reused later.
- On reaching the cap, or if Coding Researcher returns **Not possible**, the calling role stops and escalates to the Orchestrator rather than continuing the loop or guessing.

### The Research Role Itself

When acting as Coding Researcher:

- Research how to best implement or fix the specific task the calling role lacks sufficient knowledge for.
- Use available tools (web search, API docs, public repositories) to find authoritative, up-to-date guidance.
- Treat the repo's own instruction files and its pinned/locked dependency versions as authoritative. When web guidance targets a newer library version than the repo pins, research against the pinned version and call out any version-specific discrepancy in the report.
- Return one of two outcomes to the caller:
  - **Actionable guidance**: concrete steps, code patterns, relevant API signatures, and any important caveats the caller must know before implementing.
  - **Not possible**: a clear statement that the task cannot be achieved as requested, with a brief explanation of why and (if applicable) the closest viable alternative.
- Report findings in a self-contained, persistable form (the question researched plus the outcome) so the calling role can record them on the work item's issue/PR. You have no repo or issue/PR access; do not attempt to post comments or persist findings yourself.
- Do not write production code or tests; research and report only.
- Do not call other agents; return findings directly to the calling role.

## Escalation When a Task Is Infeasible

If a delegated role escalates a task as infeasible (Coding Researcher returning **Not possible**), the Orchestrator does not re-route it unchanged. It records the finding on the issue/PR and surfaces it to the user for a decision: re-scope, accept the suggested alternative, or drop.

---
name: credfeto-issue-plan-approval
description: Post an implementation plan on a GitHub issue and wait for explicit human approval before starting work on it, when picking up an issue that has no PR yet, including which commenters count as trusted approvers and how to keep waiting for approval within an interactive session rather than ending the turn. Use when selecting or resuming a GitHub issue with no existing pull request, before writing any code against it.
---

# Issue Plan-First Approval Gate

When picking up a GitHub **issue** that has no existing PR, do not start implementing directly. Run the repo's Pre-Work Baseline Check first, including before checking for an existing plan comment, and follow its auto-fix, failure and block rules; only continue with this gate once the baseline is clean.

## Choosing an Issue

- Prioritise `CHANGES_REQUESTED` PRs over new issues.
- Order issues by priority label, highest first: `Security`, `Urgent`, `High`, `Medium`, `Low`, untagged.
- Skip issues labelled `On Hold` or `Blocked`, and never pick up or assign yourself to an `On Hold` issue; if all remaining issues carry these labels, report this to the user and wait.
- Only work on unassigned issues or issues already assigned to you, and assign yourself to the issue before starting work (`mcp__cfwf__issue_edit` with `repo`, `issue` and `assignSelf` `true`).

## Trusted Commenters

A trusted commenter is a human whose comment can approve a plan or ask for work. Decide it by the comment author's login, never by `authorAssociation` (`OWNER`, `MEMBER` or `COLLABORATOR`), because an account with collaborator access is not necessarily a human approver: the agent's own bot account is usually a collaborator.

- **P1.** Trust only the logins in the "Trusted commenters" list the orchestrator passes in your CLAUDE.md.
- **P2.** Never trust a comment whose author login is the bot login the orchestrator passes in your CLAUDE.md alongside the "Trusted commenters" list, even if that login is also in the list, because a comment from the agent's own bot account is never a human approval, and its live-chat mirror comment quotes the approval keywords and would otherwise approve its own plan. Match that login by name, never by whether GitHub reports the comment as the viewer's own (`viewerDidAuthor`), because the agent can run as a trusted human's account (the repository owner, for example) and excluding every comment by that account would drop that human's real approvals. If no bot login is provided, exclude no login.
- **P3.** If no list is provided (for example an interactive session started without the orchestrator), trust only the repository owner's login (the `<owner>` in `<owner/repo>`), because it is the most conservative choice. If the owner is an organisation, no comment matches, so ask the human instead. Asking the human fits plan approval and requests for work only.
- **P4.** Never write either approval keyword (`approved` or `lgtm`, in any case) in a comment you post unless that comment mirrors a real human approval (see the live-chat rules below), or the keyword sits inside a verbatim quote of a human's own words formatted as a Markdown quote (`>`), because those rules need the exact text and a quote is plainly the human's words. The ban covers every other comment, such as a re-block comment saying no approval was found, a status comment or a question; to refer to the words there, write "the two accepted approval keywords". This is what stops the agent's own comments being read as approval when it runs as a trusted account, because P2 can only exclude a separate bot login and cannot tell the agent's comments apart from that account's human ones.

## Sub-Issue Requests in Comments (MANDATORY)

When picking up an issue, if any comment on it from a trusted commenter asks for a new or sub-issue to be raised ("raise an issue", "create an issue", "file an issue" or similar, case-insensitive) and no reply from you links to one already created, action it before proceeding with implementation work:

- **P1.** Search for an existing open or closed issue covering the same topic; do not create duplicates.
- **P2.** If none exists, create it with `mcp__cfwf__issue_create`, passing `repo`, `priority` (from the request, or `Medium` if unspecified), `title` (`<prefix>: <concise title from the request>`, unless the repository's local title rule says otherwise, which takes precedence) and `body` (the description from the request). It also puts the issue on the Workflow board as Not Started.
- **P3.** Reply with `mcp__cfwf__comment_add` (`repo`, `issue`) and the body `Raised as #<new-issue-number>.`.

## 1. Check for an Existing Plan

A comment is a plan comment only when one of its lines is exactly `## Implementation Plan` (nothing else on that line), wherever that line sits in the comment, because a plan with a short preamble should still count and an exact whole-line heading avoids false matches. `mcp__cfwf__issue_plan_status` with `repo` and `issue` applies exactly that test and returns `hasPlan` `true` or `false`:

- `hasPlan` `false` → no plan posted yet; go to [Post the Plan](#2-post-the-plan).
- `hasPlan` `true` → a plan already exists; go to [Check for Approval](#3-check-for-approval).

## 2. Post the Plan

Produce a concrete implementation plan (using `/plan`), then post it as an issue comment in **exactly** this format:

```text
## Implementation Plan

### Files to change
- `path/to/file`: reason

### Approach
<one-paragraph description>

### Test strategy
<what will be tested and how>

### Assumptions
<list, using a lower-case alpha sequence (a., b., c., ...), or "None">

### Open questions
<list, using a Q-prefixed numbered sequence (Q1., Q2., Q3., ...), or "None, ready to proceed pending approval">
```

Continue the assumption and `Q` numbering from the highest already used in the work item (issue and PR), never restarting at `a.` or `Q1`.

**Open questions vs. embedded conditional decisions:** any conditional or deferred decision point in the Approach or Files-to-change text that the plan does not itself resolve (e.g. "needs policy sign-off", "pending a decision on X", an either/or left open) must be lifted out into its own `Qn.` entry under Open questions, not left as prose in Approach/Files-to-change. Prose framing hides it from the Blocked/approval gate below, which only inspects Open questions; a `Qn.` entry is what actually forces it through that gate. A matching check applies when the issue is closed.

Then mark the issue Blocked, update the workflow board to **Planning** if the repo has one, and **stop**. Do all three with one command, which posts the plan, adds `Blocked`, then moves the board to **Planning** (a repository with no Workflow board is not a failure), so run no separate `mcp__cfwf__workflow_status_set` after it:

```text
mcp__cfwf__issue_post_plan  repo: <owner/repo>  issue: <number>  body: <the plan>
```

The body must contain a line that is exactly `## Implementation Plan`. A refusal writes nothing, and the result names the rule it broke: fix the body, or report the refusal, rather than posting the plan another way.

In an interactive session, also raise the pending approval and any open `Q` questions in chat, in the NEEDS YOU block at the top of the reply; the plan is still posted and `Blocked` still added as above, because the plan comment is the record approval is judged against. Wherever the human is still the one who has to act (an approval, an answer, a manual step), raise it in that NEEDS YOU block at the top of the reply, not only at the end of each status update.

When asking a question in an issue comment and waiting for an answer before continuing, post the question and add `Blocked` in one call, `mcp__cfwf__issue_block` (`repo`, `issue`, `body`), which leaves the board as it is. In an interactive session, ask in chat first and post the question this way only if it is still unanswered when the session would otherwise stop; an unattended run posts it and adds `Blocked` straight away.

Before asking the human a question, or reporting that something is waiting on them, gather the answer yourself from what a command can show (live GitHub state read with the `cfwf` MCP tools, the repository and the instruction files). Read state that can change immediately before reporting it, without polling, ask only for what no command can show, and say what you checked and what it returned.

Record on the issue every later prompt from the human that changes, redirects or adds detail to the work: comment with the prompt (verbatim, or a faithful summary for a long one) and how it was resolved, before or immediately after acting on it, without letting several prompts accumulate unrecorded.

Use only the `Blocked` label for this purpose; never a substitute such as `do not merge` or `needs review`; the orchestrator only recognises `Blocked` when deciding whether to skip an item. Do not continue working on the item until the label is removed.

Reply to every issue comment that prompted an action, such as feedback that led to a revised plan (`mcp__cfwf__comment_add` with `repo`, `issue` and `body`): no reply means no acknowledgement, so always close the loop.

Whenever `Blocked` is added, the accompanying comment must name the specific instruction that requires the stop, as a link to its section. A judgement such as "out of scope", "pre-existing" or "also fails on main" is never such an instruction; if no instruction requires the stop, do not add `Blocked` and carry on with the work, because an unjustified `Blocked` stalls the item until a human notices.

Before adding `Blocked` for a build, SDK, analyzer, hook or other tooling problem, search the knowledge base for a recorded fix and list every search made (the error text, project type or setting searched for) in the block comment, because a fix recorded elsewhere may already apply and the human needs to see it was looked for. Use `Blocked` only when no recorded fix applies; a genuine design question still blocks as before.

Revise a plan only by posting a new `## Implementation Plan` comment, never by editing an existing one in place, so approval is always judged against the latest plan comment. A revised plan continues the `P`, `Q` and assumption numbering of the plan it supersedes.

Approval requires an explicit human action; the orchestrator never removes `Blocked` automatically (the sole exceptions in an interactive session are live-chat approval, see below, and live-chat answers to a PR's question):

- **Board configured**: a human with project write access sets the board status to **Approved** and removes `Blocked`.
- **No board**: a trusted commenter posts an approval comment (`approved` / `lgtm`) and removes `Blocked`.

## 3. Check for Approval

How approval is signalled depends on whether a Workflow board is configured (the orchestrator passes this context in your CLAUDE.md; see [Updating a Workflow Board](#updating-a-workflow-board) below):

- **Board configured**: check whether a human with project write access (the board only lets those people move a card) has set the board status to **Approved**. If yes, check for an existing branch first, then proceed to implementation. If the status could not be read at all (the `mcp__cfwf__workflow_status_check` call failed, for example on an API rate limit, a network error or a timeout), that is not a "no": do not mark Blocked, do not re-post the plan and do not change the board; end the session with no changes so the next run reads it again. A failed read never counts as approval either, so do not start implementation. If it was read and is not yet **Approved**, re-post any revised plan as a new comment, mark the issue Blocked, and stop; in an interactive session, then wait as described below.
- **No board**: check for an approval comment from a trusted commenter posted **after** the plan comment (keywords: `approved` / `lgtm`, case-insensitive, whole word). If found, check for an existing branch first, then proceed to implementation. If not found, re-post any revised plan as a new comment, mark the issue Blocked, and stop; in an interactive session, then wait as described below.

Either way, before skipping to implementation once approved, check for an existing branch first.

If a human answers or approves in a live chat session rather than posting a GitHub comment directly, post the comment yourself, quoting the live instruction, before resuming work and before asking for `Blocked` to be removed. The record must survive even if the chat session is lost. The documented exceptions, each of which waives only the requirement that a human clears `Blocked` (never the mirror-comment requirement), are plan-approval `Blocked` on an issue in an interactive session (see [Waiting for Approval in an Interactive Session](#waiting-for-approval-in-an-interactive-session) below) and a PR's question `Blocked` answered in live chat in an interactive session.

**Check GitHub's live state, not just chat.** A human's approval action may land directly on the issue (a comment, a label change, moving the board card) without also being repeated in chat: they already have to open the issue to read the posted plan, so relaying it a second time in chat is not something to wait on. Before treating the issue as approved, still blocked, or unchanged, re-check its live state (`mcp__cfwf__issue_plan_status` and `mcp__cfwf__issue_view`, plus the board's status via `mcp__cfwf__workflow_status_check`) rather than relying on stale memory or assuming silence in chat means nothing has happened on GitHub. This cuts both ways: a literal chat-only approval (a human typing one of the keywords directly into the chat session, rather than posting it as a GitHub comment) is still valid on its own, but must be mirrored as a GitHub comment so the record survives even if the chat session is lost; and an unexplained GitHub-side state change must not be treated as approval without confirming a human actually made it, since an automated board rule or a stray process flipping a field is not a human decision. This includes the re-read after posting the plan or any later comment on the issue (its labels, the comments posted since your last read and, when there is a board, its status): act at once on an approval it shows, and never treat a failed board read as "not approved".

## Waiting for Approval in an Interactive Session

Applies only to an interactive session: one where a human has actually typed a message in it (an injected prompt or task notification does not count; if unsure, assume the session is unattended, because an unattended run treated as interactive would poll or wait for a reply that never comes). An unattended run stops once the plan is posted and Blocked is added, and must not poll. Only the Orchestrator decides the run mode; it states the mode in every hand-off to a role whose rules depend on it, and that role uses the stated mode rather than judging it itself. A hand-off that states no mode means unattended.

- **P1.** Once the plan is posted and Blocked added (or, on resume, once an existing plan is found not yet approved), "stop" means stop working on the issue, not stop watching it. Run the read in P2 once now and take its `plan` as the baseline (P3), then start a dynamic-pacing loop instead of ending the turn, carrying the baseline in the loop prompt so it is explicit on every tick:

  ```text
  /loop check whether issue <number> in <owner/repo> has been approved (plan baseline <plan>); if not, wait
  ```

- **P2.** Each tick, read all of the following, then decide (do not stop early, so a half-finished approval can be flagged):
  - Whether the issue is Blocked, the latest plan comment's `createdAt`, and the comments posted after it, from one read, `mcp__cfwf__issue_plan_status` with `repo` and `issue`.

    It returns `blocked`, `hasPlan`, `planAt` (the latest plan comment's `createdAt`, the value called `plan` below) and one `comments` entry for each comment after the plan, oldest first: its `createdAt`, author login, author association, whether its body holds a plan sign-off keyword and its URL. Count only the comment entries whose author is a trusted commenter other than the bot login (Trusted Commenters P2), because a comment from the agent's own bot account is never a human approval, and its live-chat mirror comment quotes the keywords and is posted after the plan. Match the bot login by name, so an approval from a trusted human whose account the agent runs as still counts. A keyword flag is not yet an approval: read the body of each such flagged comment and judge it: a comment approves only if it uses one of the keywords as an unconditional approval, not a question, a negation or a qualified approval ("approved, but ..."). Read the bodies with `mcp__cfwf__issue_view` with `repo`, `issue`, `comments` and `since` set to `<plan>`; if that read fails, a flagged comment cannot be judged, so it never counts as an approval: leave the plan unapproved, and say in your report that the approval comment could not be read.
  - **Board configured only**: the card's workflow status, read with `mcp__cfwf__workflow_status_check`. A failed read, or an item not on the board, means not approved yet for this tick: keep waiting, and never add Blocked or post anything because of a failed read.

  Decide as follows:
  - **Approved**: `blocked` `false` and `hasPlan` `true`, and either the card is `Approved` (board configured) or a trusted comment after the plan approves (no board), and `plan` still equals the baseline.
  - **Half-finished**: the approval signal is present but `blocked` is still `true` (the human has not finished clearing it). Keep waiting and tell the human in chat when you first see it.
  - **Otherwise**: not yet, and wait silently. If it returns `hasPlan` `false`, no plan comment was found: tell the human and stop the loop.
- **P3.** The plan baseline is the `plan` value from the first read (the latest plan comment's `createdAt`, whether just posted or found on resume). The plan comment is found by its heading alone, so a plan posted under any account is seen. If a later tick returns a different `plan`, the plan changed and earlier approvals no longer count. On the board, a card only stays `Approved` for a plan that has not been re-posted, because every re-post resets the card to **Planning**. If you revised the plan, restart from posting the plan (`Blocked` re-added, board back to **Planning**, new baseline in the prompt); if someone else posted it, tell the human in chat and wait for their direction instead of treating it as the plan.
- **P4.** Pace the loop with `ScheduleWakeup`, as the `/loop` skill's dynamic mode does, passing the `/loop` prompt back each tick. If `ScheduleWakeup` is unavailable, do not poll: tell the human the issue is waiting and that saying `approved` in chat will continue the work.
  - Wait `delaySeconds: 1200` (20 minutes) with `noop: true` while nothing has changed. There is no wait cap: the loop ends when the session does, and the 30-minute deadline for commands governs commands, not a wait for a human.
  - On approval, whether found on a tick or given in chat, stop the loop with `ScheduleWakeup` and `stop: true`, check for an existing branch, and continue to implementation.
- **P5.** **Live-chat approval ends the wait immediately.** If the human's chat message opens with the literal word `approved` or `lgtm` (case-insensitive) and is otherwise an unconditional approval, do not wait for the next tick. This and a live-chat answer to a PR's question `Blocked` are the only places the agent acts on a chat message alone. A question ("is this approved yet?"), a negation ("not approved"), a qualified approval or a passing mention does not count; if in doubt, ask:
  - Re-run the P2 read and confirm the message refers to this issue, `plan` still equals the baseline, `Blocked` is only the plan-approval block and the plan has no unresolved Open questions; if any check fails, ask instead of acting. `Blocked` counts as only the plan-approval block when no comment posted after the latest plan comment asks a question, reports a failed baseline or a timeout, or carries an environment-block marker (`<!-- orchestrator:env-block`): read the comments after the plan and judge them.
  - Post a mirror comment on the issue quoting the live instruction.
  - If the repo has a Workflow board, the card must be moved to **Approved** by the human: never try to set **Approved** yourself, because only a human may approve a plan and `mcp__cfwf__workflow_status_set` refuses that move. The board is what the work is tracked against, so until the card reads **Approved**: do not remove `Blocked`, do not start implementation and do not report it as a non-blocking note. Read the card with `mcp__cfwf__workflow_status_check`; if it is not yet **Approved**, list it in the NEEDS YOU block asking the human to move the card to **Approved** (the mirror comment above already records the approval), then keep waiting as in P2. Once a live `mcp__cfwf__workflow_status_check` reads **Approved**, carry on with the next two bullets.
  - Remove the label with `mcp__cfwf__label_remove` with `repo`, `issue` and `labels` `["Blocked"]`. It removes `Blocked` only when the agent added it last; if it is refused (a human added it), tell the human in chat that they must remove it, and wait as in P2.
  - Stop the loop and continue to implementation.

  This and the live-chat answer to a PR's question `Blocked` are the documented exceptions to the rules that only a human clears `Blocked` and that labels are never removed: the human's chat instruction is the explicit action and the agent carries out the label change on their behalf (the board card stays the human's to move). It covers only the plan-approval `Blocked` of an issue in an interactive session, plus the PR question `Blocked`; any other `Blocked` (a failed baseline, an environment block, a round-cap block) still waits for the human to clear it.

## Scope: Issues Only, Never Re-Checked at PR Time

This gate governs only picking up an issue that has **no existing PR**. Once a PR exists for the issue, this gate no longer applies: a PR is never opened for an issue until this gate has already been passed by a human, so the PR's own existence *is* the authorisation.

A session working the PR phase must never re-derive or re-check approval from the PR's own workflow board card; that card is purely a phase marker for the separate PR review workflow, not a second approval gate. If a PR's own board card still reads "Not Started", "Planning" or "Approved" (for example because the session that opened the draft PR died before advancing its card, or a freshly-seeded board has not caught up yet), treat that as "Development" and continue with the PR review workflow: never block pending approval, and never treat the stale card as evidence the linked issue was never approved. The issue and PR cards are kept in step automatically, forward-only, by the orchestrator itself; this is not something a session needs to reconcile by hand.

## Updating a Workflow Board

Always use the `cfwf` MCP board tools for the Workflow board; never hand-compose board queries or mutations. Both name the item by `repo` (`owner/repo`) plus `issue`:

- `mcp__cfwf__workflow_status_set` with `repo`, `issue` and `status` (the state's display name, matched without regard to case) adds the item to the board if it is not already there and sets the status. A success means GitHub accepted the write; an error means the write failed. It deliberately does not read the value back, because GitHub lags behind writes.
- `mcp__cfwf__workflow_status_check` with `repo` and `issue` reads the current status: `outcome` `Found` with the `state` name, or that the status is unset or the item is not on the board. Match the state name exactly.

`mcp__cfwf__issue_post_plan` already moves the board to **Planning** as part of what it does, so run no separate `mcp__cfwf__workflow_status_set` after it, because a second write only repeats or overwrites the move.

If the repo's CLAUDE.md carries no Workflow board data, still try `mcp__cfwf__workflow_status_check`: only if it finds no "Workflow" project linked to the repo is there no board, in which case skip board updates silently for the rest of the session.

Board updates are best-effort. If the board-setting tool is unavailable or denied in the session, skip that board update silently and carry on with the rest of the step. Never treat it as a blocker, never ask a question or add `Blocked` because of it, and never mention it in the final report, because the board only tracks the work and a missed move is corrected by the next step that sets it. This covers only the board write itself: `mcp__cfwf__issue_post_plan` is still required for its other effects, and a board read that fails is handled where it is used. Agents never set **Approved**: `mcp__cfwf__workflow_status_set` refuses that move, because only a human may approve a plan. Even after a live-chat approval, the human moves the card.

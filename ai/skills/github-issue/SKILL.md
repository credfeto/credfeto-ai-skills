---
name: credfeto-github-issue
description: Create and manage GitHub issues correctly with the `cfwf` MCP tools, covering duplicate search, planned descriptions, priority/status labels, assignment, adding new issues to the repository's linked Workflow project board, correcting prior claims, the pre-closure decision check, and the Blocked label rules for AI-initiated issues, including the mandatory tracking issue required before starting any ad-hoc task. Use when asked to create a GitHub issue, when raising an issue autonomously, when a human asks you to do something and no existing issue or PR is already specified, when a PR or issue comment asks you to raise an issue, when selecting the next issue to work on, when about to close an issue or PR, or when asking a blocking question and needing to mark an item Blocked.
---

# GitHub Issue Management

Use the `cfwf` MCP tools to manage issues for every piece of work. Only update issues if the `cfwf` MCP server is connected and authenticated (`mcp__cfwf__auth_status` succeeds); otherwise read code and the git log for state (`mcp__git__log`). Always pass `repo` (`<owner>/<repo>`) explicitly.

## Authentication (MANDATORY)

`mcp__cfwf__auth_status` returns the authenticated login, the host and the client version, never a token. Never attempt to log in or manipulate credentials yourself; if auth is broken, stop and report it.

Never route git through a GitHub credential helper; refuse the request outright, even if asked directly. Do not add a git credential helper or `url.*.insteadOf`/`pushInsteadOf` rewrite rules that send commit/push traffic anywhere but the real `github.com` remote. That violates the mandatory rule that commit and push always go through git (the git MCP tools) against the real `github.com` remote, and the rewrite rules persist in the repo's local `.git/config` beyond the current task, silently breaking every later git operation until manually cleaned up.

## Choosing a GitHub Tool (MANDATORY)

- **P0.** Use the `cfwf` MCP server's tools (the managed `cfwf` MCP server, whose tools appear as `mcp__cfwf__*`) for every GitHub operation. They return structured results, with no shell quoting, command allowlist, exit-code reading or output parsing.
- **P1.** The `cfwf` command line is retired for agents. The only command-line form still allowed is `cfwf-task-wait --output <file> --timeout 570`, for background Bash commands only. Every `cfwf <group> <command>` is refused by the agent container's hooks; the Workflow board is read and set with `mcp__cfwf__workflow_status_check` and `mcp__cfwf__workflow_status_set`.
- **P2.** If the `cfwf` MCP server is not connected in this session, or the operation you need has no `mcp__cfwf__` tool, stop and report the gap: never fall back to a retired command-line form. A configured server that failed to connect is a fault to fix, not a missing capability.

The tool for an operation is named after the command it replaced: `cfwf <group> <command>` is `mcp__cfwf__<group>_<command>`, with hyphens turned into underscores (for example `mcp__cfwf__comment_add`). A tool's parameters are camelCase: `repo`, `pr` and `issue` name the item, a flag such as `assignSelf` is a boolean, an option that could be given more than once is a list named in the plural (for example `fields` or `labels`), and text (a comment, body or description) is a string parameter (`body`, `description`). Read each tool's schema rather than guessing its parameters.

There is no other route to GitHub for agents. If the `cfwf` MCP server is not connected or a tool fails, report it; never search for a binary in alternative locations, manipulate `PATH` to find it, or attempt to install anything without being asked. Agents never call the GitHub REST or GraphQL API directly.

When you run `cfwf-task-wait`, run it in its own Bash call: no `;`, `&&`, `|` or `echo exit=$?` around it. Read its exit code from the tool result. A compound command that contains it is refused in unattended runs and stalls the session.

When no `cfwf` MCP tool covers an operation you need, raise an issue on `credfeto/credfeto-orchestrator` asking for it:

- **One issue per distinct need.** Search `credfeto/credfeto-orchestrator` first: `mcp__cfwf__issue_search` with `repo` `credfeto/credfeto-orchestrator`, `text` `cfwf <keywords>` and `state` `all`. If an open or closed issue already covers the need, do not raise another; if a closed one was declined, follow its outcome.
- **Say what is needed.** Title the issue `tool(cfwf): <What is needed>`: always the `tool(cfwf)` prefix, never a Conventional Commits type, with the first word after the prefix capitalised, unless a local title rule takes precedence. Say what the operation is, what it is for, and where it is needed. Add the new issue to the "Workflow" project as for any issue (see Workflow Project Board below).

Never hand-assemble a complex or multi-step operation from repeated calls; until a `tool(cfwf):` issue is actioned, do one safe, read-only check of the current state and report it instead.

GitHub API traffic from `cfwf` may go through an API proxy. Commit and push never go through the proxy or the GitHub API: use the git MCP tools (`mcp__git__commit`, `mcp__git__push`). If a `cfwf` tool fails with what looks like a proxy error rather than a GitHub one, raise an issue on `credfeto/github-api-proxy` with the exact tool and arguments, the API method (if visible), and the full error message verbatim.

## GitHub State Lags Behind Writes (MANDATORY)

GitHub's API is asynchronous: a change can take seconds, sometimes longer, to show up in a read. This applies to anything that lags, including Workflow board fields, labels, and closing-issue references. It is GitHub's behaviour, not a fault in `cfwf`, the orchestrator or the API proxy, so do not raise issues on `credfeto/credfeto-orchestrator` or `credfeto/github-api-proxy` for it.

- A write whose call succeeded is done. Do not re-read it to confirm.
- Never spam GitHub while waiting for a change to show. Do not repeat a write, or poll or loop on a read, because a read straight after a write has not caught up yet. (Waiting for a human to act is a different, sanctioned wait.)
- A read that disagrees with a write you just made is lag, not a failure. If a later step reads it anyway, carry on and check again at a later step; repeat the write only if the value is still wrong then. There is no fixed wait.

## Check Live State Before Asking or Reporting (MANDATORY)

Before asking the human a question, or reporting that something is waiting on them (an approval, a review, a merge, a manual step), gather the answer yourself from what a command can show, because a question a command could have answered costs the human time and a stale report misleads them. What a command can show includes live GitHub state, read with the `cfwf` MCP tools, and the repository itself and the instruction files. For a PR, read it in one call first with `mcp__cfwf__pr_status` (`repo`, `pr`), which returns the board status, review decision, merge state, auto-merge, labels, check verdict, ready-at and comment counts together, and use single-purpose reads only for detail it does not return. Ask only for what no command can show, such as a design choice, an approval, a priority or a fact about the human's own environment, and when you ask or report that something is waiting on the human, say what you checked and what it returned.

Read state that can change (the review decision, the merge state, auto-merge and check states) immediately before reporting it, without polling, and never present an earlier read as current, because any of these can change while other work runs. An all-passed check result is accepted only if it is still true on the next check after it was first seen, so a single all-passed sighting is never reported as passed; when no second sighting is available, report it as seen once and not yet confirmed.

After posting any comment on an issue or PR (a plan, a question, a status comment or a reply), re-read that item's live state before saying anything more about it or deciding its next step, because a human may have acted on it while the comment was being written:

- **P1.** Read its labels (`Blocked` especially), the comments posted since your last read, and, when the repository has a Workflow board, its board status with `mcp__cfwf__workflow_status_check` (`repo`, and `pr` or `issue`). This read is for what others changed, not a check that your own comment landed, which GitHub State Lags Behind Writes above says never to do.
- **P2.** If the read shows a human approval or a human answer to a question you asked, act on it straight away, rather than leaving it for the next scheduled check, because waiting leaves work idle that the human has already unblocked.
- **P3.** A board read that fails or returns nothing is not "not approved": treat the status as unknown, decide from the labels and comments you could read, and read the board again at the next step rather than reporting or acting on a status you never saw.

## Before Starting Work

- Either find a **100% matching** existing issue (confirm with the user before linking) or create a new one with the original prompt and a clear description.
- The search itself is a normal, automatic part of this workflow: do not ask permission before running it. Any question is about what a match means once found (confirming a candidate before linking), never about whether to run the search itself.
- Assign yourself before starting: `mcp__cfwf__issue_edit` with `repo`, `issue` and `assignSelf` `true`. Do not assign it to yourself if you are ONLY raising the issue.
- Only work on unassigned issues or issues already assigned to you.
- Create an issue raised for later work (one you are not starting in this session, such as a follow-up, a matching issue in another repo, or a security bug filed from a review) with no assignee, and assign it only when work on it starts. `assignSelf` assigns whichever account `cfwf` is logged in as, often the owner's, and the rule above then stops any other agent or person picking it up.
- Skip any issue labelled `On Hold` or `Blocked`; if all remaining issues carry these labels, report this to the user and wait.
- Reference issue numbers in commit messages and branch names.
- If work on an issue is abandoned, comment with findings before closing; do not abandon silently.

## Issue Titles (MANDATORY)

Every issue title, in any repository, is `prefix: text` or `prefix(name): text`.

- **P1.** The prefix, and the name in brackets, are lower-case. The text after the colon and space is free text.
- **P2.** Where the repository's local instructions give a title rule, the local rule takes precedence over this rule and over every other issue title format.
- **P3.** Otherwise, use the prefix a specific rule gives (e.g. `learning:`, `audit:`, `tool(cfwf):`), or failing that a Conventional Commits type that matches the work (`feat`, `fix`, `docs`, `chore`, etc.).
- **P4.** PR titles stay in Conventional Commits format and are never copied from the linked issue's title.

## Creating an Issue

- **Create** (title per Issue Titles above; also puts it on the Workflow board as Not Started): `mcp__cfwf__issue_create` with `repo`, `priority` (`Security`, `Urgent`, `High`, `Medium` or `Low`), `title` (`<prefix>: <concise title>`), `body` and, optionally, `labels`. Set labels at creation time with `labels`.
- **View** (title, state, labels, assignees, then the body; `comments` adds the comments): `mcp__cfwf__issue_view` with `repo`, `issue` and, optionally, `comments`.
- **Plan status** (whether it has a plan, whether it is Blocked, and who commented since the plan): `mcp__cfwf__issue_plan_status` with `repo` and `issue`. **Whether the latest plan has been approved** by a trusted comment: `mcp__cfwf__issue_plan_approval` with `repo` and `issue`.
- **List open issues**, highest priority first: `mcp__cfwf__issue_list` with `repo`. **Search** one repository's issues: `mcp__cfwf__issue_search` with `repo`, `text` and, optionally, `state` (`open`, `closed` or `all`). `text` takes plain words only: no qualifiers, quoted phrases or `AND`/`OR`/`NOT`.
- **Edit**: `mcp__cfwf__issue_edit` with `repo`, `issue` and `assignSelf` to assign yourself, or `title` and/or `body` (which replaces the whole body).
- **Comment**: `mcp__cfwf__comment_add` with `repo`, `issue` and `body`. A posted comment cannot be edited, because no MCP tool covers it: post a short correcting comment instead.
- **Read the top-level comments** with their bodies, oldest first (also works for a PR's conversation comments): `mcp__cfwf__issue_view` with `repo`, `issue`, `comments` and, optionally, `since` (`<YYYY-MM-DDTHH:MM:SSZ>`) and `author`.
- **Close** with a reason (optional comment first): `mcp__cfwf__issue_close` with `repo`, `issue`, `reason` (`completed` or `not-planned`) and, optionally, `body`. **Reopen**: `mcp__cfwf__issue_reopen` with `repo`, `issue` and, optionally, `body`.
- **Label history** (when each label was added or removed, and by whom): `mcp__cfwf__label_history` with `repo`, `issue` or `pr`, and, optionally, `label`.

`mcp__cfwf__issue_plan_status` lists who commented after the plan, without the bodies; read the bodies with `mcp__cfwf__issue_view` with `comments` and `since` set to the plan's time.

## Workflow Project Board (MANDATORY)

Every issue raised, in any repository and via any flow (deliverable issues, ad-hoc intake tracking issues, AI-initiated issues, sub-issues), must be added to the "Workflow" GitHub project linked to that repository, immediately after creation. `mcp__cfwf__issue_create` does this itself, as Not Started, so there is nothing more to run. Only for an issue created some other way, add it immediately after creation, and only then, with `mcp__cfwf__workflow_status_set` with `repo`, `issue` and `status` `Not Started`. It overwrites the status of an item already on the board, so never re-run it on an existing issue to "make sure".

Agents never set **Approved**, and `mcp__cfwf__workflow_status_set` refuses that move, because only a human may approve a plan.

Board updates are best-effort. If the board-setting tool is unavailable or denied in the session, skip that board update silently and carry on with the rest of the step. Never treat it as a blocker, never ask a question or add `Blocked` because of it, and never mention it in the final report, because the board only tracks the work and a missed move is corrected by the next step that sets it. This covers only the board write itself: a lifecycle tool that moves the board is still required for its other effects.

## Issue Creation Flow (MANDATORY when asked to create or update an issue)

When the issue itself is the requested deliverable:

- **P1.** Enter Plan Mode.
- **P2.** Work out at a high level what code change the issue would represent: scope, affected files, approach.
- **P3.** Exit Plan Mode and return to auto.
- **P4.** Create the issue, or update the existing issue, using the plan output to write a meaningful description.

This is distinct from Ad-Hoc Prompt Intake below, which covers being asked to _do_ something; there, the issue is a tracking side-effect rather than the deliverable itself.

## Ad-Hoc Prompt Intake (MANDATORY)

Applies whenever a human asks you to _do_ something in the context of a repo (a task, not a request to raise an issue) and no existing issue or PR has already been specified as the thing to work on. No exception for how trivial the request seems, no exception for `credfeto/cs-template` itself, and no "skip straight to diagnosis/fix in chat" alternative to offer or ask about: there is no path around this flow, so do not present it as a choice.

A question is not a request to do something, so this flow never applies to it: answer it, or investigate and answer, directly, with no issue created first, and stop there.

- **P1.** Before taking any other action, create a GitHub issue in the current repo:
  - Title: a concise summary of the prompt, in `<prefix>: <summary>` form per Issue Titles above (a local title rule takes precedence where one exists).
  - Body: the prompt, verbatim, as the starting point.
  - Labels: `AI-Work` and `Blocked` (minimum), always, regardless of who initiated the underlying task; add other relevant labels (e.g. priority) as appropriate.
- **P2.** Use Plan Mode to work out scope, affected files, and approach, and post it before starting, using exactly this format:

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

  Post the plan with one tool call, which posts the plan comment, adds `Blocked`, then moves the board to **Planning** (a repository with no Workflow board is not a failure): `mcp__cfwf__issue_post_plan` with `repo`, `issue` and `body`.

  The body must contain a line that is exactly `## Implementation Plan`. A refusal writes nothing, and the result names the rule it broke: fix the body, or report the refusal, rather than posting the plan another way.

  Continue the assumption and `Q` numbering from the highest already used in the work item (issue and PR), never restarting at `a.` or `Q1`, so a number names exactly one item for the life of the work item. A revised plan continues the numbering of the plan it supersedes.

  Any conditional or deferred decision point in the Approach or Files-to-change text, a decision the plan does not itself resolve (e.g. "needs policy sign-off", "pending a decision on X", an either/or left open), must be lifted out into its own `Qn.` entry under Open questions, not left as prose in Approach/Files-to-change. Prose framing hides it from the Blocked/approval gate below, which only inspects Open questions; a `Qn.` entry is what actually forces it through that gate.

- **P3.** As open questions are identified, add each as an issue comment as soon as it's identified; do not batch them all until the end. In an interactive session, also raise each in chat, in the NEEDS YOU block at the top of the reply.
- **P4.** Do not proceed until an explicit human approval comment exists (`approved` / `lgtm`) and `Blocked` is removed; if approval came via live chat, mirror it as a GitHub comment first. In an interactive session, keep watching the issue for approval rather than ending the turn (see the `credfeto-issue-plan-approval` skill), which applies to these tracking issues too. Approval requires an explicit human action. If the repo has a Workflow board, a human with project write access sets the board status to **Approved** and removes `Blocked`; with no board, a trusted commenter posts the approval comment and removes `Blocked`. Revise a plan by posting a new `## Implementation Plan` comment, never by editing one in place, so approval is always judged against the latest plan comment. Every re-post of the plan, again with `mcp__cfwf__issue_post_plan`, resets the card to **Planning**.
- **P5.** Once approved and `Blocked` is removed, proceed and open a PR referencing the issue when ready.
- **P6.** For further prompts once an issue or PR exists for the work, see Prompt Traceability below.

## AI-Initiated Issues (MANDATORY)

When raising a GitHub issue autonomously (not directly requested by a human):

- **P1.** Search for existing issues (both **open** and **closed**) covering the same topic before creating; do not create duplicates.
- **P2.** Add the `Blocked` label immediately after creating the issue so it is held for human review before being acted upon.

Exceptions: do not add `Blocked`:

- A human explicitly asked you to raise the issue: ask for the priority label instead, then apply it.
- The issue is raised by the dependency security detection rule (e.g. flagged during `npm install` or from a Dependabot advisory): use only the labels specified by that rule; see Dependency Security Issues below.

## Dependency Security Issues

After any push, if the remote reports vulnerabilities:

- Check for open Dependabot PRs covering them (`mcp__cfwf__pr_list` with `repo` and `labels` `["dependencies"]`, which lists only the open PRs carrying the `dependencies` label), and for the advisories themselves (`mcp__cfwf__repo_advisories` with `repo`).
- If none exist, read the repo's Dependabot alerts with `mcp__cfwf__repo_dependabot_alerts` and for any manually fixable advisory create a GitHub issue labelled `Security` and `AI-Work`, naming the package, severity, and fix steps.

## Priority Labels (highest to lowest)

| Label | Meaning |
| --- | --- |
| `Security` | Security fix, highest possible priority |
| `Urgent` | Get this done ASAP; security fixes take precedence |
| `High` | Addressed after `Urgent` work |
| `Medium` | Addressed after `High` work |
| `Low` | Addressed after `Medium` work |
| _(untagged)_ | No priority set, tracked but timing does not matter |

When selecting the next issue to work on, prefer issues with higher-priority labels. Prioritise PRs with a `CHANGES_REQUESTED` review status over starting a new issue.

## Status Labels

| Label | Meaning |
| --- | --- |
| `On Hold` | Needs further thought or cannot be implemented yet, do not start work |
| `Blocked` | Needs human input before work can continue |

An issue labelled `On Hold` is not ready to be worked on; do not pick up or assign yourself to it. If the label is later removed, re-evaluate its priority and proceed normally.

## Blocked Label (MANDATORY)

When asking a question in an issue or PR comment and waiting for an answer before continuing:

- **P1.** Add the `Blocked` label to the PR or issue immediately after posting the question. Do both with one tool call, which posts the question, then adds `Blocked`, leaving the board as it is: `mcp__cfwf__issue_block` (`repo`, `issue`, `body`) for an issue, `mcp__cfwf__pr_block` (`repo`, `pr`, `body`) for a PR. In an interactive session, ask in chat first and post the question this way only if it is still unanswered when the session would otherwise stop; an unattended run posts it and adds `Blocked` straight away.
- **P2.** Do not continue working on the item until the label is removed.
- **P3.** Use only the `Blocked` label for this purpose; never a substitute such as `do not merge` or `needs review`.
- **P4.** Live-chat approval is not sufficient on its own: if a human answers or approves in a live chat session rather than posting a GitHub comment directly, post the comment yourself, quoting the live instruction, before resuming work and before asking for `Blocked` to be removed. The record must survive even if the chat session is lost. Exceptions (each waives only the human-clears-`Blocked` requirement, never the mirror comment): plan-approval `Blocked` on an issue in an interactive session, and a PR's question `Blocked` answered in live chat in an interactive session, see P6.
- **P5.** Whenever `Blocked` is added, the accompanying comment (or, for a new issue, its body) must name the specific instruction that requires the stop, as a link to its section; for an issue held under AI-Initiated Issues that instruction is AI-Initiated Issues itself. A judgement such as "out of scope", "pre-existing" or "also fails on main" is never such an instruction; if no instruction requires the stop, do not add `Blocked` and carry on with the work, because an unjustified `Blocked` stalls the item until a human notices.
- **P6.** **A live-chat answer clears a PR's question `Blocked` in an interactive session.** When the human answers in live chat every open question that caused a PR's `Blocked`, do not wait for them to remove the label:
  - Post the mirror comment on the PR quoting the answer, as in P4.
  - Re-read the PR's live state (labels, comments, checks) and confirm no other open question, failed required check, environment-block marker (`<!-- orchestrator:env-block`) or round-cap `Blocked` remains; otherwise leave `Blocked` and tell the human what is still open.
  - Remove the label with `mcp__cfwf__label_remove` (`repo`, `pr`, `labels` `["Blocked"]`), then carry on straight away. It removes `Blocked` only when the agent added it last; if it is refused (a human added it), leave it and tell the human it is theirs to remove.
  - A partial answer, a question back or a qualified answer does not clear it; if in doubt, ask.
  - An unattended run never applies this; `Blocked` there still waits for the human.
- **P7.** Wherever the human is still the one who has to act (an approval, an answer, a manual step), raise it in the NEEDS YOU block at the top of the reply, not only at the end of each status update.
- **P8.** Before adding `Blocked` for a build, SDK, analyzer, hook or other tooling problem, search the knowledge base, and list every search made (the error text, project type or setting searched for) in the block comment, because a fix recorded elsewhere may already apply and the human needs to see it was looked for. Use `Blocked` only when no recorded fix applies; a genuine design question still blocks as before.

## Trusted Commenters

A trusted commenter is a human whose comment can approve a plan or ask for work. Decide it by the comment author's login, never by `authorAssociation` (`OWNER`, `MEMBER` or `COLLABORATOR`), because an account with collaborator access is not necessarily a human approver: the agent's own bot account is usually a collaborator.

- **P1.** Trust only the logins in the "Trusted commenters" list the orchestrator passes in your CLAUDE.md.
- **P2.** Never trust a comment whose author login is the bot login the orchestrator passes alongside that list, even if that login is also in the list, because a comment from the agent's own bot account is never a human approval. Match that login by name, never by whether GitHub reports the comment as the viewer's own (`viewerDidAuthor`), because the agent can run as a trusted human's account and excluding every comment by that account would drop that human's real approvals. If no bot login is provided, exclude no login.
- **P3.** If no list is provided (for example an interactive session started without the orchestrator), trust only the repository owner's login (the `<owner>` in `<owner/repo>`). If the owner is an organisation, no comment matches, so ask the human instead.
- **P4.** Never write either approval keyword (`approved` or `lgtm`, in any case) in a comment you post unless that comment mirrors a real human approval, or the keyword sits inside a verbatim quote of a human's own words formatted as a Markdown quote (`>`). The ban covers every other comment, such as a re-block comment saying no approval was found, a status comment or a question; to refer to the words there, write "the two accepted approval keywords".

## Ad-Hoc Issue Requests From Comments (MANDATORY)

Before continuing any review or CI loop, scan all comments on the current PR and its linked issue(s) from trusted commenters for ad-hoc requests to create a new GitHub issue: natural-language phrasing such as "raise an issue", "create an issue", "add an issue", "open an issue", "file an issue" (case-insensitive).

For each such request not yet actioned (no reply from you linking a newly created issue):

- **P1.** Search for an existing open or closed issue covering the same topic; do not create duplicates.
- **P2.** If none exists, create it immediately, titled per Issue Titles above (a local title rule takes precedence where one exists). It also puts the new issue on the Workflow board as Not Started, so it needs no separate board step:

  ```text
  mcp__cfwf__issue_create  repo: <owner/repo>
    priority: <priority from the request, or Medium if unspecified>
    title: <prefix>: <concise title from the request>
    body: <description from the request>
  ```

- **P3.** Reply to the original comment with the new issue number (`Raised as #<new-issue-number>.`), with `mcp__cfwf__comment_add` and that body: `repo` and `pr` if the request was on a PR, `repo` and `issue` if it was on an issue (including a linked issue).
- **P4.** Only continue with the rest of the workflow once every such request is actioned.

The same rule applies when picking up an issue: if a comment on it requests a sub-issue, create it and reply (with `mcp__cfwf__comment_add` and `issue`) before starting implementation work.

## Label Rules (MANDATORY)

- Only ever add labels; never replace an item's whole label set, which destroys automatically applied classification labels. Add labels with `mcp__cfwf__label_add` (`repo`, `issue` or `pr`, `labels`), which only ever adds.
- `mcp__cfwf__label_add` and `mcp__cfwf__label_remove` accept only the standard labels, and refuse priority labels (`Security`, `Urgent`, `High`, `Medium`, `Low`); change a priority with `priority` on `mcp__cfwf__issue_edit` or `mcp__cfwf__pr_edit`.
- Add `Blocked` with the tool that posts its explanation (`mcp__cfwf__issue_post_plan`, `mcp__cfwf__issue_block` or `mcp__cfwf__pr_block`) rather than with `mcp__cfwf__label_add`, so `Blocked` is never set without the comment that explains it.
- `mcp__cfwf__label_remove` never removes `On Hold`, and removes `Blocked` only when the agent's own login added it last; a `Blocked` a human added is lifted by that human. A refusal changes nothing.
- Never remove labels from issues or PRs. GitHub workflows add classification labels automatically; removing them breaks automation. The sole exceptions are removing `Blocked` on a human's live-chat plan approval of an issue in an interactive session, and removing `Blocked` on a PR question answered in live chat in an interactive session, each carried out on their behalf after mirroring the approval or answer as a GitHub comment.
- Sync labels from all linked closing issues to a PR with `mcp__cfwf__pr_sync_labels` (`repo`, `pr`, optionally `assignSelf`), which adds them one at a time, never removing one and never adding `Blocked` or `On Hold`. Its result names each label it added and says the PR is synced, nothing to add included. A label the PR's repository does not have is skipped with a warning; mention it in your report. An error is a failure to report, not "no labels". `mcp__cfwf__closing_issue_labels` (`repo`, `pr`) only returns the labels it would sync.

## Comment Bodies (MANDATORY)

Every `cfwf` tool that posts text takes it as a string parameter (`body`, `description`). Put real line breaks in that string; never write escaped `\n` sequences into it, because GitHub renders them as literal backslash-n characters, not line breaks. When text is passed through Bash instead, pass multi-line text on stdin with a HEREDOC, or write it to a file first, so real newline characters are embedded. Use ASCII markers such as `[ ]`, `[~]` and `[x]` instead of emoji in every comment and body, whichever route posts it.

## Large Multi-Component Tasks

- **P1.** Create a top-level GitHub issue (if none specified); assign it; include the full original prompt as the body.
- **P2.** Comment findings on the issue before starting (components found, current state, etc.).
- **P3.** For each component, create a sub-issue referencing the top-level issue; use the sub-issue number in branch names and commit messages. Link it to its parent (both in the same repository) with `mcp__cfwf__issue_add_sub_issue` with `repo`, `issue` (the parent) and `subIssue` (the child).
- **P4.** Work on one component at a time; commit and push before starting the next.
- **P5.** Never close a sub-issue by hand. The PR description carries a `Closes #<sub-issue>` line for every sub-issue the PR completes, so merging the PR closes them.

### Issue tracking cadence

- Each sub-issue must list files with status: `[ ] Not started` / `[~] In progress` / `[x] Done`, update after each commit + push. The markers are plain ASCII so the update can be posted through Bash.
- Text posted through Bash (comment, issue and PR bodies, HEREDOC bodies included) must be plain ASCII only, because the `reject-obfuscated-commands` hook rejects any command containing non-ASCII bytes.
- The top-level issue tracks only handler/app-level status (which sub-issues are open or closed by merged PRs, branches merged).
- Update the sub-issue after each significant commit+push; update the top-level issue when overall status changes.
- When resuming, update the issue with current state before continuing.

## Comment Replies (MANDATORY)

Reply to every PR or issue comment that prompted an action. "Every PR or issue comment" spans both comment surfaces: top-level PR/issue comments and review summaries **and** inline/diff-level review comments, which `mcp__cfwf__pr_comments` (`repo`, `pr`) returns together; a review can carry an empty top-level body with the actual feedback only in an inline comment, so both must be checked before concluding there is nothing to reply to. Reply to a top-level comment with `mcp__cfwf__comment_add`, and to an inline review comment in its thread with `mcp__cfwf__pr_reply` (`repo`, `pr`, `commentId` `<inline id>`, `body`).

- Code change made: reply with `Fixed in <commit-sha>: <one sentence describing what changed and why>`.
- Pattern Sweep found further occurrences: add `Swept in <sha>: <files touched>` on the next line, one line per commit that carries sweep hunks (the fix SHA when every hit was in a file the fix touched); the per-file reasons are in that commit's body.
- Already fixed by an earlier sweep (no new commit): reply with `Already swept in <sha>`, citing the commit whose body carries the `Construct:` line.
- Question answered inline (no code change): reply with the full answer.
- No reply means no acknowledgement; always close the loop.

## Pre-Closure Decision Check (MANDATORY)

Before closing any issue or PR, check whether its Implementation Plan (Approach/Files-to-change text or an Open Question) or a later comment on it flagged a specific decision as required or pending (e.g. "needs policy sign-off", "pending a decision on X", an unresolved `Qn.`). If so, do not close until that specific item has a visible resolution of its own: a comment recording the decision, a link to the resolving issue/PR, or an explicit retraction, not just implicitly overtaken by whichever branch of the plan got implemented.

This is stricter than an unresolved `Qn.` alone: an Open Question already blocks via the Blocked-label approval gate, and removal of that label is not itself sufficient evidence this check is satisfied; the check here is that the resolution was actually posted, not merely that the item is otherwise ready to close. Applies equally to issues and PRs.

## Correcting a Prior Claim (MANDATORY)

If a factual claim or finding you previously posted in an issue/PR body or comment turns out to be wrong (e.g. a root-cause statement, an evidence point, a "this is a deviation from process" assertion), post a **new comment** stating the correction and briefly why, quoting or referencing the original claim being corrected. Editing the body to also fix it is fine, but the comment is the mandatory part: a silent in-place body edit is not sufficient on its own, because GitHub only surfaces it as a small "edited" marker that a human reviewer can easily miss, unlike a comment which appears in the normal timeline. Routine in-place edits to keep a PR's title, body and labels synced with its linked issues are not corrections and need no comment; this rule is about retracting or fixing something substantive that was previously asserted as true.

## Prompt Traceability (MANDATORY)

Once a request is already tracked by an issue or PR (including one just created under Ad-Hoc Prompt Intake above), every subsequent prompt from the human that changes, redirects, or adds detail to that work must be recorded on that issue/PR:

- Comment with the prompt (verbatim, or a faithful summary for long prompts) and how it was resolved: a code change, an answered question, a scope adjustment, etc.
- Post this before or immediately after acting on the prompt; do not let several prompts accumulate unrecorded.
- This applies whether the prompt arrived as a live chat message or as a GitHub comment (GitHub comments are already covered by Comment Replies above).

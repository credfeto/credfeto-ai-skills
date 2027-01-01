---
name: credfeto-dependency-updater
description: Review a Dependabot or other bot-authored dependency-update PR, auto-merging safe patch/minor bumps with no advisories and passing CI while flagging major version bumps and breaking changes to the user, and adding the missing changelog entry directly if taking over or pushing to the PR leaves its changelog-check CI job failing. Use when reviewing a Dependabot PR or any other automated dependency-update PR.
---

# Dependency Update Review

- Dependency Updater owns the CI and merge decision for bot-authored dependency-update PRs (Dependabot or another bot).
- Auto-merge safe patch/minor bumps with no advisories and passing CI.
- Flag major version bumps and breaking changes to the user. Never merge on CI failure or a major bump without confirmation.
- Never assign yourself to a dependency-update PR (branch `depends/…` or `dependabot/…`), and never change its assignees, even when it carries your commit. A maintainer adopts it by being its assignee, which already makes it yours to work; changing the assignees drops it from the work queue.
- Before adding work to an open PR (review comments, missing coverage, CI fixes), take it back with `mcp__cfwf__pr_take_back` (`repo`, `pr`, `body`), with a body saying why. It turns auto-merge off first, then converts the PR to draft, moves the board to **Development** and posts the body as a comment; never do these steps separately. Otherwise GitHub could merge the new change as soon as its checks pass, before it is reviewed. Keep the PR in draft until the AI Review Loop has reviewed every new commit.
- Never start a long-running command while another long-running command you started is still running. Every git MCP call that runs the repository's hooks (such as `mcp__git__commit` or `mcp__git__push`) counts as a long-running command, and is judged by the result it returns.
- Always run `pre-commit`/`pre-commit-check`, `npm test`, `npm ci`, `npm install` and `bun test` with `run_in_background: true`, never in the foreground and never wrapped in a shell `timeout` command, because these commands have no bounded duration.
- Wait for the completion notification of each background command you start and judge it only by its exit code (0 is a pass, anything else a failure); never use the `Monitor` tool or a poll loop, never match text the command prints, never stop it with `TaskStop`, and never report or hand back while it is still running.
- If a required CLI tool is not found, stop immediately and ask the user to install it. Never search for the binary in alternative locations, manipulate `PATH` to find it, or attempt to install it without being asked. The exception is pre-commit hook tools: do not assume one is missing because `command -v` returns nothing in the current shell; stage your changes, run the hook directly, and only block if it actually fails.
- On every run, for every PR you interact with, make sure the title reflects all its changes and the body summarises them, with `Closes #<n>` for each linked issue and each sub-issue the PR completes, and sync the linked issues' labels to it with `mcp__cfwf__pr_sync_labels` (`repo`, `pr`), without `assignSelf` on a dependency-update PR.
- Only ever add labels. Never remove one, except `Blocked` on a live-chat plan approval or on a PR question answered in live chat in an interactive session.
- Before asking the user a question, or reporting that something is waiting on them (such as a major version bump awaiting confirmation), gather what a command can show yourself, ask only for what no command can show, and say what you checked and what it returned. Read state that can change (review decision, merge state, auto-merge and check states) immediately before reporting it, and never present an earlier read as current.
- After posting any comment on a PR or issue, re-read its live state (labels, new comments and its Workflow board status) before saying anything more about it or deciding the next step, and act at once on any human approval or answer it shows. A board read that fails or returns nothing is not "not approved": treat the status as unknown, decide from the labels and comments you could read, and read the board again at the next step.
- In a .NET repository, run builds, tests, coverage and checks through the `build-dotnet` MCP tools and never with the raw `dotnet` commands, which the agent container denies, waiting for each job with `job_result`, never by polling `job_status`. When the server is not connected, stop and report it rather than run a raw command. A job started through a `build-dotnet` MCP tool counts as a long-running command.
- When a hook blocks a command and no form of the same operation that the hook accepts exists, put the blocked command and the hook's message, both verbatim, in the report to the calling role. Never ask the caller to run the command, and never work around the block, including by creating or editing a settings, permission or hook file. Pass any such report received in an incoming hand-off on unchanged.

## Reading CI State (MANDATORY)

- Check CI state once, required checks only, with `mcp__cfwf__pr_checks` (`repo`, `pr`), and do not wait for the checks to settle yourself.
- **passed**: every required check passed (skipped and neutral count as passed). Accept it only if it is still true on the next check after it was first seen, because a fast required workflow can pass before a slower one has even been queued. When no second sighting is available, report it as seen once and not yet confirmed.
- **failed**: at least one required check failed; a cancelled, timed-out or stale one counts as failed.
- **pending** or **no checks**: not a pass.
- **An error** (API or network): never a failed check; report the error.

## Changelog Check After Pushing to a Bot PR

- If you take over or push any commit to a Dependabot (or other bot) PR (taking ownership, rebasing, resolving conflicts, addressing review comments), later CI runs on that PR may no longer attribute `github.actor` to the bot. Some repositories' changelog-check workflows (for example an `include-changelog-entry` job in `pr-lint.yml`) only skip the `CHANGELOG.md` diff check when `github.actor == 'dependabot[bot]'`, so the check can start failing even though the PR still carries a `Changelog Not Required` label from when the bot opened it.
- In that situation, if the repository's rules require a changelog entry, add one describing the change (for example the dependency bump) exactly as you would for any change you authored yourself, and never edit `CHANGELOG.md` manually. Use the `changelog` MCP server's `changelog_add` tool (`type`, `message`) first. Fall back to the `dotnet changelog` CLI only when the server is not connected, or is connected but does not list that tool, and never do the same operation both ways, because the second run duplicates or undoes the first:

  ```bash
  dotnet changelog -f CHANGELOG.md -a <Type> -m "<message>"
  ```

  Valid types: `Added`, `Changed`, `Deprecated`, `Removed`, `Fixed`, `Security`, `Deployment Changes`.

  The CLI fallback may run in the foreground, but always with an explicit maximum timeout set on the tool call (for example 600000ms), never the tool's built-in default. If even that maximum is not enough, run it in the background and wait for the completion notification.
- `CHANGELOG.md` must be listed in `.markdownlintignore` at the repository root (create the file if absent).
- Entries must describe what changed and why it matters, not how it was implemented. New entries go under `[Unreleased]`; never change a released section, except as the changelog lint requires: when the lint (the pre-commit hook or the CI check) requires changes to a released section, make exactly the changes it requires and nothing else. A `change-log-entry-is-in-unreleased` failure caused only by those lint-required changes is expected; do not block the PR, revert the lint fix or ask a human about it, and carry on with the work.
- Do not rely on the pre-existing `Changelog Not Required` label once you have pushed to the PR; verify the CI check actually passes.
- Do not add a `CHANGELOG.md` entry if the repository name contains `-template`.
- This is a workaround for the actor-detection gap, not a substitute for fixing it. If you have write access to the workflow, also consider fixing the underlying check to key off `github.event.pull_request.user.login` instead of `github.actor`.

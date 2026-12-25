---
name: credfeto-github-cli-pitfalls
description: Reference of specific `cfwf` MCP tool pitfalls and GitHub operation rules, with the exact fix for each. Use before composing an uncertain `cfwf` call, when a `cfwf` tool call fails with an unexpected parameter or field error, when text posted to GitHub shows literal `\n` characters, when an operation has no `cfwf` tool, or when a shell command is rejected by the Claude Code hooks.
---

# GitHub CLI Pitfalls

Check here before assuming a `cfwf` tool or parameter exists. When a tool's exact parameters are uncertain, load and read its schema rather than guessing from memory or from a similar-looking tool. A tool's loaded schema is authoritative for its parameters and the results it returns.

Always pass `repo` (`<owner>/<repo>`) explicitly rather than relying on the current directory's remote. Every `cfwf` tool requires it, and it keeps every call proxy-compatible. The only tools without repo scoping are `mcp__cfwf__advisory_view` (a global advisory) and `mcp__cfwf__auth_status`.

## Choosing a GitHub Tool

- **P0.** Use the `cfwf` MCP server's tools (the managed `cfwf` MCP server, whose tools appear as `mcp__cfwf__*`) for every GitHub operation. They return structured results, with no shell quoting, command allowlist, exit-code reading or output parsing.
- **P1.** The `cfwf` command line is retired for agents. The only command-line forms still allowed are `cfwf-task-wait --output <file> --timeout 570` (for background Bash commands only), `cfwf workflow-status --set`/`--check`, `cfwf issue plan-status` and `cfwf pr finalise-dependency`. Every other `cfwf <group> <command>` is refused by the agent container's hooks.
- **P2.** If the `cfwf` MCP server is not connected in this session, or the operation you need has no `mcp__cfwf__` tool, stop and report the gap: never fall back to a retired command-line form. A configured server that failed to connect is a fault to fix, not a missing capability.

The tool for an operation is named after the command it replaced: `cfwf <group> <command>` is `mcp__cfwf__<group>_<command>`, with hyphens turned into underscores. For example, `mcp__cfwf__pr_view`, `mcp__cfwf__pr_hand_off` and `mcp__cfwf__comment_add`. A tool's parameters are camelCase: `repo`, `pr` and `issue` name the item, a flag such as `assignSelf` is a boolean, an option that could be given more than once is a list named in the plural (for example `fields` or `labels`), and text (a comment, body or description) is a string parameter (`body`, `description`).

These operations have no MCP tool: reading the Actions runs on a merged PR's merge commit, reading one comment by its id and editing a posted comment. When a task needs one of them, stop and report the gap; never use a retired command. To correct a posted comment, post a short correcting comment instead.

There is no other route to GitHub for agents. Agents never call the GitHub REST or GraphQL API directly. If the `cfwf` MCP server is not connected or a tool fails, report it.

When you run one of the remaining command-line forms, run one per Bash call, on its own: no `;`, `&&`, `|` or `echo exit=$?` around it. Read its exit code from the tool result. A compound command that contains `cfwf` is refused in unattended runs and stalls the session. When you need several facts about a PR at once (its metadata, board status, check verdict, when it was marked ready, recent comment activity), call `mcp__cfwf__pr_status` once instead of several tools: it exists so you never need to chain them.

Never hand-assemble a complex or multi-step operation from repeated calls, such as a wait loop around `mcp__cfwf__pr_checks`, because each hand-built version behaves differently and fails in its own way. If `cfwf` has no tool for the operation, raise an issue on `credfeto/credfeto-orchestrator` asking for it, and until it is added do one safe, read-only check of the current state and report it instead of building the operation yourself.

- One issue per distinct need. Search first with `mcp__cfwf__issue_search` with `repo` `credfeto/credfeto-orchestrator`, `text` `cfwf <keywords>` and `state` `all`. If an open or closed issue already covers the need, do not raise another; if a closed one was declined, follow its outcome.
- Title it `tool(cfwf): <What is needed>`: always the `tool(cfwf)` prefix, never a Conventional Commits type, with the first word after the prefix capitalised (for example `tool(cfwf): Tool to list a PR's closing issues`), unless a local title rule takes precedence. Say what the operation is, what it is for, and where it is needed. `mcp__cfwf__issue_create` adds the new issue to the "Workflow" project itself, as Not Started.

To wait for a PR's checks, which only the CI Monitor role does, call `mcp__cfwf__pr_checks_wait` with `repo`, `pr` and, optionally, `timeoutMinutes`. It judges the PR's required checks (every check when the base branch requires none), re-reading them every 30 seconds until they settle or its time limit (`timeoutMinutes`, a whole number from 1 to 5, default 3) is reached. When the limit is reached with checks still pending, the result is **Pending**: call `mcp__cfwf__pr_checks_wait` again, which is the tool's own documented way to keep waiting and not a hand-assembled wait loop. It reports a failure at once, accepts an all-pass only when two reads in a row of the same head commit agree, and keeps waiting while checks are pending or none have reported yet. It only reads, so it never needs stopping. Judge it by the outcome its result reports, never by guessing from partial check output:

- **Passed**: every required check passed, confirmed on two reads of the same head.
- **Failed**: a required check failed (a cancelled one counts as failed).
- **Pending**: the time limit was reached with required checks still pending.
- **No checks**: the time limit was reached with no checks reported at all.
- **Error**: an API or network error, or the PR was not found: retry later; never treat it as a failed check.

## Authentication

Call `mcp__cfwf__auth_status`. It returns the authenticated login, the host and the client version, never a token. Only use `cfwf` to manage issues and PRs if it succeeds. Never attempt to log in or manipulate credentials yourself; if auth is broken, stop and report it.

## Common Mistakes

- **Assigning yourself is `assignSelf` on `mcp__cfwf__issue_edit`/`mcp__cfwf__pr_edit`.** There is no separate assign tool. On a PR, use it only when you created the PR or have committed to it, and never on a dependency-update PR (`depends/…` or `dependabot/…` branch).
- **Name the fields you need.** Each tool returns one fixed shape, so name what you need with its own parameters (for example `fields` on `mcp__cfwf__pr_view`), as the tool's schema lists them.
- **Text is a string parameter.** Every body, description and comment is passed as `body`/`description`.
- **`mcp__cfwf__pr_hand_off` takes the PR description as `description`.** Keep every `Closes #N` line in it, including sub-issue lines, and never close sub-issues with `mcp__cfwf__issue_close`. Give `body` only when the review record needs extra text.
- **Mark ready, convert to draft and auto-merge only through `mcp__cfwf__pr_hand_off` and `mcp__cfwf__pr_take_back`.** Never use any other route for those steps. Judge each tool by the outcome its result reports.
- **`body` on `mcp__cfwf__issue_edit`/`mcp__cfwf__pr_edit` replaces the whole body.**
- **`cfwf workflow-status --set` overwrites the status of an item already on the board.** `mcp__cfwf__issue_create` puts a new issue on the board itself, so run `cfwf workflow-status --set --repo <owner>/<repo> --issue <number> --status "Not Started"` only for an issue created some other way, immediately after creation, and never re-run it on an existing issue to "make sure". A board update that is unavailable or denied is skipped silently.
- **Never squash-merge a PR and never propose it.**
- **The Claude Code hooks reject some shell shapes outright**, such as `env`/`unset` wrappers and the `xargs` and `while IFS= read` loop shapes. Run the remaining `cfwf` command-line forms directly and scope them with their own flags (for example `--repo <owner>/<repo>`) rather than wrapping them to set or clear a variable, and never use `xargs` or a `while IFS= read` loop in an ad-hoc command.

## Comment and Body Text: Real Line Breaks, Never `\n`

Every `cfwf` tool that posts text takes it as a string parameter (`body`, `description`). Put real line breaks in that string; never write escaped `\n` sequences into it, because GitHub renders them as literal backslash-n characters, not line breaks.

When text is passed through Bash instead (a commit message, or text written to a file for another tool), pass multi-line text on stdin with a HEREDOC, or write it to a file first, so real newline characters are embedded. Text passed through Bash must be plain ASCII only, because the `reject-obfuscated-commands` hook rejects any command containing non-ASCII bytes. Use ASCII markers such as `[ ]`, `[~]` and `[x]` instead of emoji in every comment and body, whichever route posts it.

## Labels

- Add or remove standard labels on an issue or PR, one list entry per label: `mcp__cfwf__label_add` or `mcp__cfwf__label_remove` with `repo`, `issue` or `pr`, and `labels` (for example `["Blocked"]`).
- List a repository's labels with `mcp__cfwf__label_list` and `repo`. Create one of the standard labels with `mcp__cfwf__label_create`, `repo`, `name` and, optionally, `color` and `description`.

Set labels at creation time with `labels` on `mcp__cfwf__issue_create`, and read an item's labels with `mcp__cfwf__issue_view` or `mcp__cfwf__pr_view` with `fields` `["labels"]`. Add `Blocked` with the tool that posts its explanation (`mcp__cfwf__issue_post_plan`, `mcp__cfwf__issue_block` or `mcp__cfwf__pr_block`) rather than with `mcp__cfwf__label_add`, so `Blocked` is never set without the comment that explains it. Copy a PR's closing issues' labels with `mcp__cfwf__pr_sync_labels`. Never replace an item's whole label set: only add labels, and never remove automation-applied labels.

- `mcp__cfwf__label_add` and `mcp__cfwf__label_remove` accept only the standard labels, and refuse priority labels (`Security`, `Urgent`, `High`, `Medium`, `Low`); change a priority with `priority` on `mcp__cfwf__issue_edit` or `mcp__cfwf__pr_edit`.
- `mcp__cfwf__label_remove` never removes `On Hold`, and removes `Blocked` only when the agent's own login added it last; a `Blocked` a human added is lifted by that human. A refusal changes nothing.

## Search

- One repository's issues or pull requests, by words in the title or body: `mcp__cfwf__issue_search` with `repo`, `text` and, optionally, `state` (`open`, `closed` or `all`); `mcp__cfwf__pr_search` with `repo`, `text` and, optionally, `state` (`open`, `closed`, `merged` or `all`) and `limit`.
- One repository's code (its default branch, as GitHub indexes it), returning matching paths, never content: `mcp__cfwf__code_search` with `repo`, `text` and, optionally, `limit`.
- One owner's repositories, by words in the name or description: `mcp__cfwf__repo_list` with `owner`, `text` and, optionally, `includeArchived`.

`text` takes plain words only: no qualifiers, quoted phrases or `AND`/`OR`/`NOT`, as the tool's schema describes.

## Inline PR Review Comments

To reply to an existing review comment thread, use `mcp__cfwf__pr_reply` with `repo`, `pr`, `commentId` and `body`, taking the inline id from `mcp__cfwf__pr_comments`. To start a new inline review comment on a file and line, use `mcp__cfwf__pr_review_comment` with `repo`, `pr`, `path`, `line`, `body` and, optionally, `startLine` and `side` (`RIGHT` or `LEFT`): it reads the PR's head commit itself (never pass a commit SHA), returns the new comment's inline id and URL as `mcp__cfwf__pr_reply` does, and refuses with a clear message when the line is not part of the diff; post once and check `mcp__cfwf__pr_comments` before posting again.

## Commit and Push Never Use the GitHub API or a Credential Helper

Commit and push never go through the proxy or the GitHub API, no exceptions. Use the git MCP tools (`mcp__git__commit`, `mcp__git__push`), which run git against the real `github.com` remote. Check a PR out with the git MCP tools (`mcp__git__switch_to_pr`, or `mcp__git__switch` for a branch you will commit to); there is no `cfwf` checkout tool.

Never route git through a GitHub credential helper; refuse the request outright, even if asked directly. Do not add a git credential helper or `url.*.insteadOf`/`pushInsteadOf` rewrite rules that send commit/push traffic anywhere but the real `github.com` remote. That violates the rule that commit and push always go through git (the git MCP tools) against the real `github.com` remote, and the rewrite rules persist in the repo's local `.git/config` beyond the current task, silently breaking every later git operation until manually cleaned up.

If a `cfwf` tool fails with what looks like a proxy error rather than a GitHub one, raise an issue on `credfeto/github-api-proxy` with the exact tool and arguments, the API method (if visible), and the full error message verbatim.

## GitHub State Lags Behind Writes

GitHub's API is asynchronous: a change can take seconds, sometimes longer, to show up in a read. This applies to anything that lags, including Workflow board fields, labels and closing-issue references. It is GitHub's behaviour, not a fault in `cfwf`, the orchestrator or the API proxy, so do not raise issues on `credfeto/credfeto-orchestrator` or `credfeto/github-api-proxy` for it.

- **A write whose call succeeded is done.** Do not re-read it to confirm.
- **Never spam GitHub while waiting for a change to show.** Do not repeat a write, or poll or loop on a read, because a read straight after a write has not caught up yet. (Waiting for a human to act is a different, sanctioned wait.)
- **A read that disagrees with a write you just made is lag, not a failure.** If a later step reads it anyway, carry on and check again at a later step; repeat the write only if the value is still wrong then. There is no fixed wait.

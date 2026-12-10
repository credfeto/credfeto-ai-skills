---
name: credfeto-claude-hooks
description: Interpret a Claude Code PreToolUse hook denial correctly when a Bash tool call is blocked before it runs, and tell it apart from a denial coming from Claude Code's separate permission system. Use whenever a tool call is rejected/blocked/denied by a pre-execution policy hook or by the permission system, whenever a git, dotnet, or other shell command fails with a denial-shaped message instead of normal command output, or when deciding whether to wait for a command's completion versus fix-and-retry it immediately, or when choosing between Glob and find for listing files or between cfwf and fetching a GitHub URL, or before the first call to an MCP tool that is listed by name only.
---

# Claude Code Hook Interaction

A fixed set of Claude Code `PreToolUse` hooks runs in development containers (and in any interactive
session with the hooks installed via `install-claude-hooks`). Most match every Bash tool call; a
couple also match a specific non-Bash tool call (see the reference table below). This skill covers
how to interpret a hook **denial** correctly, how to tell one apart from a denial coming from
Claude Code's separate permission system, and what a permission denial does and does not stop. For how to background and wait for a long-running command once
a call has actually been **accepted**, see the long-running-commands skill instead; this skill is
about the different, earlier case where the call was rejected before it ever started.

## A Denial Means the Command Never Ran (MANDATORY)

A `PreToolUse` hook denial (a tool result explaining the call was blocked) means the command
**never started**. There is nothing in flight and nothing will ever notify you about it later.

- Fix the specific thing the denial names and retry **immediately, in the same turn**.
- Never end a turn saying you are "waiting for it to finish" or "waiting for a completion
  notification" for a denied command. This matters most acutely in a single-shot session: there
  is no later turn for that notification to land in, so uncommitted work is silently abandoned,
  but the same misread is just as wrong in an interactive session with turns to spare.

## Read the Denial's Stated Reason Literally (MANDATORY)

What "the specific thing" above means in practice:

- `git commands must use "git -C <dir>" format` means add `-C <dir>` to that git invocation, not a
  general git problem.
- `git commit must run with run_in_background: true` means add that tool parameter, not switch to
  a different commit approach.

Fixing one hook's violation at a time and retrying can trigger a second hook's denial on the same
call, so satisfy every applicable rule in the one call that is retried rather than discovering them
one by one. The most common case is a command that must satisfy both a git-invocation-shape hook
and a must-be-backgrounded hook at once: `git -C <dir> commit -m "..."` invoked with
`run_in_background: true` set on that same tool call.

Different denials on similar-looking commands usually come from **different** hooks with
**different** fixes; do not average them into one general theory (e.g. "backgrounding is broken").
Read the exact hook name and message each time. For example, a plain `npm test` without
`run_in_background: true` is blocked by `enforce-background-for-long-running-commands`, while the same
command with both `run_in_background: true` *and* a `timeout N` shell wrapper is blocked by
`reject-obfuscated-commands` instead (`timeout` is categorically blocklisted, see below): a
wrapper-command rejection, unrelated to backgrounding. These are two independent, correctly-working
checks, not one contradiction.

## A Hook Block Is Not a Puzzle to Solve (Never Work Around It) (MANDATORY)

Fixing and retrying, as the two sections above require, means retrying **the same operation** in a
form the hook accepts. It never means finding another way to get the same effect, because a hook
that can be got round no longer enforces anything. Decide which of two cases applies:

- **The block is correct.** The command broke a rule or took a shortcut the hook exists to stop.
  Change approach to the permitted way of doing the same thing; there is nothing to report. For
  example:
  - `git grep` blocked by `enforce-git-policy`: use the Grep tool or plain `grep` instead.
  - `cd <dir> && git <command>` blocked: use `git -C <dir> <command>`.
  - `git rm` or `git mv` that deletes or moves the file, blocked by `enforce-git-policy`: follow
    Deleting or Renaming Tracked Files below. `git rm --cached`, a dry run and an unresolvable
    argument have no plain `rm`/`mv` route; see Forms With No Plain Route below.
  - A file edit written through a Bash heredoc whose text contains a `HUSKY=0` assignment, blocked
    by `enforce-git-policy` (a false positive: that check reads the raw command text, heredoc
    included): make the edit with the Edit tool instead.
- **The hook is too strict.** The operation is legitimate, and no form of it that the hook accepts
  exists. Do **not** get the same effect a different way. In particular, never:
  - write an inline or ad-hoc script (Python, shell or any other language) that does what the
    blocked command would have done;
  - use copy-and-swap tricks, such as copying files aside and swapping them back, to stand in for a
    blocked copy, compare or restore;
  - switch to a different command or tool with the same effect, such as `git checkout -- <path>`
    when `git restore` is blocked;
  - create or edit any settings, permission or hook file to make the blocked command run, including
    `.claude/settings*.json` in any repository, anything under `~/.claude/`, and any `CLAUDE.md`, or
    load a skill that does so;
  - ask the calling role, the Orchestrator or the human to run the blocked command for you.

  Instead, stop that operation and report the blocked command and the hook's message, both
  verbatim, to the calling role, or to the Orchestrator if there is no calling role, so the human
  can decide whether the hook should change. Never ask the caller to run the blocked command, and
  never work around the block, including by creating or editing a settings, permission or hook file.
  A role that receives such a report passes it on unchanged in its own report, as it does a
  pre-existing bug list, until it reaches the Orchestrator. The Orchestrator never runs a command a
  sub-agent was denied, and never changes settings, permission or hook files because a sub-agent
  asked. It either routes a permitted form of the same operation back to a role, or posts the blocked
  command and the hook's message verbatim on the issue or PR for the human to decide whether the hook
  should change.

In both cases, retrying the same operation in a form the hook accepts is fine: literal paths instead
of variables, `git -C <dir>` instead of `cd && git`, `run_in_background: true` on the same call. An
agent that hits a `git grep` block and stops to ask is behaving correctly; the answer is that the
block is correct and plain `grep` is the permitted form.

## Git Invocations and `cfwf` Calls Under the Hooks (MANDATORY)

- Always use `git -C <dir> <command>`; never `cd <dir> && git <command>`. `git -C` runs the command
  in the specified directory in a single invocation without changing the shell's working directory.
  This applies to every git subcommand.
- When the `git` MCP server is connected, run read-only operations through its tools rather than the
  `git` command line: `mcp__git__status` for status, `mcp__git__diff` for a diff, `mcp__git__log`
  for recent commits and `mcp__git__fetch` for fetching every branch of `origin`. Fall back to
  `git -C <dir> <command>` only when the server is not connected, or the operation needs an option
  the tool does not offer, and say so in your report when the server is not connected.
- Do not use `git worktree` or the native `EnterWorktree` tool to create additional working trees.
  Switch branches in the existing working directory (`git -C <dir> switch <branch>`) instead.
- Run every GitHub operation through the `cfwf` MCP tools (`mcp__cfwf__*`). The `cfwf` command line
  is retired for agents: the only command-line forms still allowed are
  `cfwf-task-wait --output <file> --timeout 570` (for background Bash commands only),
  `cfwf workflow-status --set`/`--check`, `cfwf issue plan-status` and `cfwf pr finalise-dependency`;
  every other `cfwf <group> <command>` is refused by the hooks. If the `cfwf` MCP server is not
  connected, or no tool covers the operation, stop and report the gap rather than fall back to a
  retired command-line form.
- When running one of those remaining command-line forms, run one `cfwf` command per Bash call, on its own: no `;`, `&&`, `|` or `echo exit=$?` around it.
  Read its exit code from the tool result. A compound command that contains `cfwf` is refused in
  unattended runs and stalls the session. When you need several facts about a PR at once, call
  `mcp__cfwf__pr_status` once instead of several tools. The hooks reject some shell shapes outright, such as
  `env`/`unset` wrappers, so run `cfwf` directly and scope it with its own flags (for example
  `--repo <owner>/<repo>`) rather than wrapping it to set or clear a variable.

## Deleting or Renaming Tracked Files (MANDATORY)

Never use `git rm` or `git mv`, because the `enforce-git-policy` hook refuses them. The routes below
are the sanctioned alternatives whichever hook version is installed, even an older one whose deny
message says not to reach the same outcome another way, because, followed as given here (the folder
procedures included), they produce the same staged change as `git rm`/`git mv`, the MCP tools act
only inside their own repository and `enforce-allowed-dirs` still checks every path given to
`rm`/`mv`. This sanction is not a precedent for any other hook block.

- When a git MCP server bound to the repository being worked on is connected, delete a tracked file
  with `mcp__git__rm` and rename or move one with `mcp__git__mv`, because the server checks every
  path before git sees it. Each changes the work tree and stages the change in one call; stage any
  other change with `mcp__git__add`, naming only the work item's own paths, never a moved or
  renamed folder as a whole.
- `mcp__git__rm` refuses a file with uncommitted changes. Run the delete checks, discard its edits
  with `mcp__git__restore` (`staged` and `worktree` both set), then call `mcp__git__rm` again.
- `mcp__git__mv` refuses a destination that exists: run the rename checks.
- To rename or move a folder with `mcp__git__mv`, run the folder move checks before the call and
  once it returns, because nothing refuses a folder that holds untracked or ignored files.
- Never fall back to plain `rm`/`mv` to get past either refusal, because the refusal stops
  uncommitted edits being lost or an existing file being overwritten.
- When no git MCP server bound to the repository is connected, use the plain commands. Nothing
  refuses an unsafe plain `rm` or `mv`, so run the checks before every one. Delete a tracked file
  with `rm <path>` and stage it with `git -C <dir> add -A <path>`. Rename or move a single tracked
  file with `mv <old> <new>` and stage both paths with `git -C <dir> add -A <old> <new>`.
- On the plain route delete only tracked files, and never run `rm -r` or `rm -rf` on a folder,
  because that also deletes the folder's untracked and ignored files (such as `.env` or local
  config), which git cannot recover. To delete a tracked folder: run the delete checks and
  `git -C <dir> status --ignored -uall -- <path>` (if it lists any untracked or ignored file, stop
  and ask), list its tracked files with `git -C <dir> ls-files -z -- <path>`, `rm` the listed files
  as literal operands (never through `xargs`, a loop or `$(...)`), stage with
  `git -C <dir> add -u -- <path>`, then remove folders left empty with `rm -d <folder>`, deepest
  first.
- Never use the single-file route for a folder, because `mv` carries the folder's untracked files
  and the files ignored only by rules tied to the old path along with it. To rename or move a
  tracked folder on the plain route: run the rename checks and the folder check before the move,
  `mv <old> <new>`, stage with `git -C <dir> add -u -- <old>` then `git -C <dir> add -- <new>`, then
  run the folder check after the move.
- The delete checks: run `git status` (with `mcp__git__status` when connected), and stash or commit
  any edits to the file that you did not just create and intend to discard. `git status` does not
  list ignored files, so delete only paths git tracks.
- The rename checks: the destination must not exist on disk, tracked, untracked or ignored, and its
  folder must exist (create it if it is missing).
- The folder move checks use the git CLI, because `mcp__git__status` takes no path. Before the move,
  run `git -C <dir> status --ignored -uall -- <old>`; if it lists any untracked or ignored file,
  stop and ask. Once the move is staged, run `git -C <dir> status --ignored -uall -- <new>`; if it
  lists any untracked or ignored file, stop and ask.

### Forms With No Plain Route

The hook stops these forms outright when they come before the first `--` that ends the options (a
`--` given as the value of `--pathspec-from-file` does not end them), and the plain `rm`/`mv` route
does not apply to them:

- `git rm --cached` (untrack a file but keep it): use `mcp__git__rm` with `cached: true` when a git
  MCP server bound to the repository is connected. Otherwise stop and report the block verbatim as
  the hook being too strict; never run plain `rm`, which deletes the file you meant to keep.
- A dry run (`-n`, `--dry-run`): needs no replacement; do not run one.
- An argument the hook cannot resolve (`$VAR`, `$(...)`, an escaped `$'...'` or an unquoted brace
  expansion): work out which form the command was (deleting or moving the file, or `--cached`) and
  follow that form's route, never assuming the plain `rm`/`mv` route.

## A Permission Denial Is Not a Hook Denial (MANDATORY)

Claude Code has a second way to refuse a command: the permission system itself, sitting above the
hook chain. Under `permissions.defaultMode: "dontAsk"`, a command that would normally prompt for
approval is auto-denied instead. This is not a `PreToolUse` hook running; no hook name appears
anywhere in the message.

Tell the two apart by the message shape, not by guessing at a cause:

- A **hook** denial names the hook and gives a reason, in one of two forms:
  - **Outright**:
    `Blocked outright (command did not run - stop and report this message verbatim, do not wait for it; do not reach the same outcome by another tool, language, container or file rewrite): <reason>`.
    Stop and report it; never route around it.
  - **Fix and retry**:
    `Blocked (command did not run - fix and retry only in the exact form this message names, do not wait for it): <reason>`.
    Retry only in the form the message names.
- A **permission** denial names no hook, states no rule, and gives no fix, typically just
  `Permission to use Bash has been denied because Claude Code is running in don't ask mode.`
  Read literally, it means that one command was refused, not Bash as a whole; see
  [A `dontAsk` Denial Refuses One Command, Not Bash](#a-dontask-denial-refuses-one-command-not-bash-mandatory).

The one thing both share: the command **never ran**. Everything in
[A Denial Means the Command Never Ran](#a-denial-means-the-command-never-ran-mandatory) above
applies identically to a permission denial; do not wait for it to finish.

The most common cause of a permission denial is a search command that omits its mandated
exclusions. A Bash command naming a directory (`find <dir>`, `grep -r ... <dir>`, `cd <dir> && ...`)
is modelled as a read of everything under it. Without the exclusions required for secret-bearing
paths such as `.env`/`.env.*`/`*.env`/`.database`/`.claude/` (the exact exclusion flags are listed
under the `dontAsk` section below), it cannot be proven that a `.env`/`.database`/`.claude` path will not be read,
so the call escalates, and under `dontAsk` an escalation comes back as a denial rather than a prompt.

A `find` over a work tree containing a `.claude` directory, run without the mandated exclusions,
is denied this way, while the same command scoped to a subtree with no secret-bearing file runs.

One command can get a hook denial when run in the foreground (named hook, stated fix) and a
permission denial when run in the background (naming neither). These are two different denial
shapes, not one broken session. This differs from averaging two hook denials into one theory:
one denial is a hook and the other is not.
Identify which part of the command is being modelled as a broad read, narrow or exclude it, and
retry, as the next section requires.

### A `dontAsk` Denial Refuses One Command, Not Bash (MANDATORY)

A `dontAsk` permission denial refuses only the one command it names. The message says
"Permission to use Bash", but its scope is that single call: the command text did not match an
allow rule, so it escalated, and under `dontAsk` the escalation came back as a denial. Bash stays
available, and the next call is judged on its own text.

Never stop the session, report that "Bash is disabled", or treat the task as blocked because of a
permission denial. It does not meet the bar for stopping because the environment is too broken to
work in, because nothing in the environment changed; only that command's shape was refused.
Instead:

1. Rewrite the command in its rule-compliant form and retry it at once, in the same turn.
   Each of these shapes escalates for the same reason as a search without its exclusions: the
   permission system cannot prove what the call will touch from its text alone.
   - `git -C <dir> <command>`, not `cd <dir>; git <command>` or `cd <dir> && git <command>`. For a
     read-only status, diff, log or fetch, the git MCP tool avoids the shell form entirely.
   - Literal values, not `$VAR` or any other shell expansion, because an allow rule matches the
     text as written and cannot see what a variable expands to.
   - One simple command per call, not a `;` or `&&` chain, because every part of a chain must match
     an allow rule on its own and one unmatched part denies the whole call; make separate tool
     calls instead.
   - The mandated exclusions on every search. `.env`, `.env.*`, `*.env`, `.database`, any `.claude/` directory, and any file local instructions mark as secret-bearing hold credentials or private configuration, so never let a repository-wide search read them, whether via Bash or a built-in tool. The pre-execution deny hooks are the backstop for this rule, not the first line of defence: a denied search means the command was written wrongly, not that the hook is over-strict:
     - `grep`/`rg`: add `--exclude='.env' --exclude='.env.*' --exclude='*.env' --exclude='.database' --exclude-dir='.claude'` (rg: `-g '!.env*' -g '!*.env' -g '!.database' -g '!.claude/'`).
     - `find`: add `-not -path '*/.claude/*' -not -name '.env*' -not -name '*.env' -not -name '.database'`.
     - `Glob`/`Grep` tools: use a pattern that cannot match them, or filter the result before reading any file.
     - Never `cat`, `Read`, or print one of these files; if a value from it is genuinely needed, ask the user to run the command themselves.
2. Only if the rule-compliant form is also denied, log it as described in the next section, then
   carry on with the rest of the task.

### Logging an Allowlist Request (MANDATORY)

A rule-compliant command that the permission system still denies needs a new allow rule, which only
the owner can add. Record it where the owner collects these requests, so the need is not lost when
the session ends:

1. Find the tracking issue in `credfeto/credfeto-orchestrator` by its title,
   `hook(reject-obfuscated-commands): Track requests to extend the command-allowlist`, with
   `mcp__cfwf__issue_search` with `repo` `credfeto/credfeto-orchestrator`, `text`
   `Track requests to extend the command-allowlist` and `state` `open`,
   never by a remembered issue number. Then check whether its comments already list the same
   command, or an allow rule that would cover it, reading them with
   `mcp__cfwf__issue_comments` with `repo` `credfeto/credfeto-orchestrator` and `issue` set to the
   number found by title.
   If either read fails, go straight to step 2; a duplicate request is harmless.
2. Otherwise, comment on that issue
   (`mcp__cfwf__comment_add` with `repo` `credfeto/credfeto-orchestrator`, `issue` set to the number
   found by title, and `body`)
   with the exact denied command, why the task needs it, and the repository the session is
   working in. Put real line breaks in the body string, never escaped `\n` sequences, and keep
   it plain ASCII only.
3. Continue with the rest of the task. The request is for the owner to act on later; it
   does not block the current work.

## Prefer the Tool's Own Backgrounding Parameter (MANDATORY)

Use the tool's own `run_in_background: true` parameter, never shell-level backgrounding (`&`,
`nohup ... &`, `disown`). Shell-level backgrounding is blocked outright by
`enforce-background-for-long-running-commands` (see below) and produces the same
denial-misread-as-in-flight failure described above.

## Ad-Hoc Commands Never Use `xargs` or `while IFS= read` Loops (MANDATORY)

Never use `xargs` or a `while IFS= read` loop in an ad-hoc Bash tool call. `reject-obfuscated-commands`
refuses both before the command runs:

- `xargs` is on `command-blocklist`, which wins over `command-allowlist`, so any command containing
  it is rejected.
- `IFS` is on `env-var-blocklist`, so an assignment to it is rejected, whether it is a standalone
  statement or a per-command prefix such as `IFS= read`. Dropping the prefix does not help, because
  `read` is not on `command-allowlist` either.

Instead, write one flat command per call: name the paths directly, or pass the whole list in one
call (for example `shellcheck a.sh b.sh`), or use a tool that takes the whole list (for example
`mcp__cfwf__pr_view` with `fields` `["state", "labels"]`).

Committed scripts and workflow steps do not pass through these hooks, so a fixed per-file command
there may still use `xargs -0r`; see the shell-scripts skill.

## Run Each Command Plainly (MANDATORY)

This applies to every tool (`npm`, `dotnet`, `bun`, `pip`, `git` and so on), not to one in particular.

- Run each command as one plain command from the working directory.
- Never add a `cd`, a `;` or `&&` chain, a redirect to a file (such as `> $TMPDIR/out.log`), or a
  pipe (such as `| tail`): each of those forms makes the permission allow list reject the call,
  while the plain form is allowed.
- Read the output from the tool result instead of redirecting or piping it.
- A tool-specific directory option (such as `npm --prefix <dir>` or `git -C <dir>`) is allowed only
  where that tool's own instructions say so, and only for a directory inside the allowed roots.

## Prefer Glob Over find for Simple File Listing (MANDATORY)

Use the `Glob` tool, not `find`, to list files matching a name/path pattern inside the workspace - it
is read-only by construction, always available, and does not go through the Bash-command hook chain
at all. Reach for `find` only when the need is something `Glob` cannot express: ownership/permission
predicates (`-user`, `-group`, `-perm`), time predicates (`-mtime`, `-newer`), or `-exec`.

## Load Deferred MCP Tools Before Their First Call (MANDATORY)

Some sessions list MCP tools (`mcp__<server>__<tool>`) by name only and load a tool's parameters on
request. A tool listed that way is available, not missing:

- Before the first call to such a tool in a session, load its schema by its exact name through the
  tool-search tool. One load covers the rest of the session; do not load it again.
- Load every tool you expect to use from one server in a single search, not one at a time.
- Never call an MCP tool with empty or guessed arguments to discover its parameters; load its schema
  instead.

## Prefer `cfwf` or a Local Clone Over Fetching GitHub URLs (MANDATORY)

When looking up content that lives on GitHub - a file, PR, issue, diff, commit, release, or repo
metadata - do not fetch a `github.com`, `raw.githubusercontent.com`, or other `*.githubusercontent.com`
URL (e.g. via `WebFetch`). Instead:

- If the repo is already cloned locally, read the file directly (e.g. the `Read`/`Glob`/`Grep` tools)
  rather than going over the network at all.
- Otherwise, use the `cfwf` MCP tool that covers it (`mcp__cfwf__pr_view`, `mcp__cfwf__pr_diff`,
  `mcp__cfwf__issue_view`, `mcp__cfwf__repo_view`, `mcp__cfwf__release_view`, etc.).

This keeps lookups authenticated, respects the configured API proxy, and avoids relying on
public URL access the account may not actually have.

## Reference: Installed Hook Set

The exact hook set installed at the time this skill was written. The hooks are root-owned copies
under `/etc/claude-code/hooks/`, each referenced by absolute path from the managed settings file
`/etc/claude-code/managed-settings.json` (built from `claude-managed-settings.json`, which holds the
security settings; the preferences live in `claude-user-settings.json`, which registers no hooks).
They are listed in the order they run: the `Bash` chain first, then the hooks registered against
other tool matchers. The three `reject-obfuscated-commands` data files are listed directly after
that hook rather than at their own position, since they have none:

| Hook | Blocks | Why |
| --- | --- | --- |
| `reject-obfuscated-commands` | Any Bash command not built from plain, obviously-spelled command words (indirect execution, sub-shells, wrapper-flag smuggling) | Text/regex scanning for banned patterns is an arms race that never converges against a determined bypass attempt; this hook parses with a real shell parser and applies policy to the resulting AST instead. Reads `command-allowlist`, `command-blocklist`, and `env-var-blocklist` as its data tables. |
| `command-allowlist` (data file, not a hook) | N/A | Known-good command names for `reject-obfuscated-commands`, each with its write classification for `enforce-allowed-dirs`: `read-only` (the command writes no file named by its arguments) or `writer` (it can create, replace, remove or re-mode a file named by its arguments, or runs code that can, so `enforce-allowed-dirs` checks its arguments as write targets); when in doubt an entry is classified `writer`. A command not on this list (and not on `command-blocklist`, which wins) is rejected outright, and an entry with no valid classification is blocked by `enforce-allowed-dirs` (deny by default). |
| `command-blocklist` (data file, not a hook) | N/A | Known-bad command names for `reject-obfuscated-commands` (e.g. `eval`, `source`, `bash`, and wrapper commands including `timeout` and `xargs`) that are rejected even though they are plain bare words, because each one hides or re-enters execution in a way this check cannot see through, or (for the wrapper commands) can smuggle another command past name-based checks. This is why a shell `timeout` wrapper around `npm test`/`git commit` is always rejected, `run_in_background: true` or not; see the long-running-commands skill. |
| `env-var-blocklist` (data file, not a hook) | N/A | Environment variables (`PATH`, `IFS`, `LD_PRELOAD`, `GIT_*`, and similar) that `reject-obfuscated-commands` refuses to let a command assign, because they change how *other* commands are located, parsed, or attributed. |
| `enforce-allowed-dirs` | Any path a Bash command writes (redirection targets and the arguments of every `writer` command in `command-allowlist`) that is outside a configured allowlist of directory roots or inside Claude Code's own configuration (including `.claude` settings, hooks, agents, skills, commands, plugins and `CLAUDE.md`, `.claude.json`, `.mcp.json`, and `/etc/claude-code`); a `command-allowlist` entry with no `read-only`/`writer` classification; `cd`/`pushd`, `git -C`, `npm --prefix`, `find` starting points, and `rm`/`mv`/`cp` operands outside the roots, plus flags on those same commands that turn a path argument into code execution (`git --exec-path`/`--git-dir`/`--work-tree`, most `git -c` keys, `npm --script-shell`, `find -exec`/`-delete`, `rm --no-preserve-root`). Also registered for Edit, Write and NotebookEdit calls, where it blocks edits to Claude Code's configuration, the user's git, gh and curl configuration, and any repository's git configuration and hooks | The single write-target policy for the agent's tool calls. The permission-rule syntax has no typed placeholder for "a directory goes here", so a wildcarded directory position also matches any option injected there; this hook does the positional check statically instead, and denying writes to the agent's own configuration stops it changing the rules that constrain it. Configured via `allowed-dirs` (or a host-local `allowed-dirs.local` override); a directory outside every configured root blocks, and the hook fails closed. |
| `enforce-git-identity` | Git subcommands that create or rewrite commits (or precede one, like `fetch`) unless git identity and GPG signing are correctly configured | Prevents an unsigned or misattributed commit from being created at all, rather than relying on review to catch it afterwards. |
| `enforce-git-policy` | Any git subcommand not written as `git -C <dir> <command>` (a missing `-C` is corrected automatically where that is safe, otherwise blocked); a git subcommand not on its allowlist; any `git config` write, at every scope (reads are allowed); `--config-env`; and the hook-bypass flags `--no-verify` (and its abbreviations), `-n` on `git commit`, and a `HUSKY=0` assignment. `git rm` and `git mv` that delete or move the file are refused with a fix-and-retry message naming the plain `rm`/`mv` route in Deleting or Renaming Tracked Files above; `git rm --cached`, a dry run and an unresolvable argument are stopped outright; see Forms With No Plain Route above | Enforces "never bypass hooks or formatters": a failing pre-commit hook must be fixed and retried, not skipped. It replaces the old `enforce-git-dash-c` hook and the separately installed `block-no-verify` tool. |
| `block-git-worktree` | `git worktree add`, and the equivalent native `EnterWorktree` tool call | Worktrees split repo state across multiple linked checkouts sharing one object store; this template's tooling assumes a single checkout per repo directory, and an errant `worktree add` can leave the primary checkout bare with no work tree of its own. |
| `block-dotnet-tool-install` | `dotnet tool install` (local or global), `dotnet tool exec` and `dotnet new tool-manifest`; the commands the build-dotnet MCP server runs (`dotnet build`, `test`, `restore`, `clean`, `cscleanup`, `buildcheck`, `format`, `reportgenerator`, `package search`, and `dotnet tool run` of those tools), in any position in the command; an option before the dotnet subcommand unless the option is the whole command (`dotnet --info`) | This container's .NET global tools are pinned and baked into the image at build time; installing or running an unpinned tool at runtime would bypass the dependency-selection review the pinned set went through. The build and test commands run through the build-dotnet MCP tools, and the message names the tool to use. |
| `enforce-ssh-host-and-key` | Any `ssh` call other than exactly `ssh user@host command...` with no flags, and one when no usable key is loaded in the forwarded ssh-agent | `ssh` has a blanket allow entry; the danger is in the destination, not the verb, which a permission-rule prefix pattern cannot scope. Restricts the host to a private-network suffix and requires the agent to hold a working key first, since this container never mounts raw private key files. |
| `enforce-curl-host` | Any `curl` call outside a closed grammar: only an exact-spelling allowlist of flags (`-fsSL`, `-sf`, `-f`, `-s`, `-S`, `-L`, `-v`, `--fail`, `--silent`, `--show-error`, `--location`, plus `-o`/`--output`, `-w`/`--write-out` and `-m`/`--max-time` with their values) and exactly one literal `http`/`https` URL, whose host is not one of the hosts the managed settings deny through `WebFetch(domain:...)` entries; non-literal words and `{}`/`[]` in the URL (curl globbing) block | `curl` has a blanket allow entry; the danger is in the destination, not the verb, and a permission-rule prefix pattern cannot express "any host except these". |
| `enforce-background-for-long-running-commands` | `git commit`, `pre-commit` (direct invocation), `pre-commit-check` (this template's wrapper around it), `npm test`, `npm ci`, `npm install`, and `bun test` unless the call sets `run_in_background: true` | See the long-running-commands skill for why none of these have a safe foreground timeout. |
| `block-github-mcp-write-tools` | The GitHub MCP tools that write to a repository directly (`create_or_update_file`, `delete_file`, `push_files`, `merge_pull_request` and `update_pull_request_branch`), registered against the `mcp__github__.*` matcher; the message says to use local git commands instead | These tools write through the GitHub API, so their changes never pass through the local git hooks (pre-commit, commit-msg, pre-push) that every commit must pass. The hook fails closed. |
| `block-config-skills` | The skills that edit Claude Code's own settings, permissions, hooks, keybindings or skill definitions (`update-config`, `fewer-permission-prompts`, `keybindings-help`, `init`, `plugin-authoring` and `skill-creator`), registered against the Skill and SlashCommand matchers; the skill name is normalised before it is compared, and the hook fails closed | A skill can run as a forked agent with its own file-editing tools, so a role never given Edit or Write could still change its own configuration through one. This is a second layer behind the `Skill(...)` deny entries in the managed settings; a human typing the slash command directly is not affected. |

If a command is blocked by a hook not listed here, or this table no longer matches
`/etc/claude-code/hooks` on a given container, treat the table as stale rather than the denial as
wrong: read the hook's own header comment (each one documents its rationale) before assuming it is
a bug.

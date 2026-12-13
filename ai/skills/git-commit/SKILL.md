---
name: credfeto-git-commit
description: Commit and push changes safely, covering branch checks, build/test gates, Conventional Commits format, push cadence, and the additional GPG-signing and hook-escalation rules that apply when acting as the Committer agent. Use whenever about to commit, stage, or push changes in any repository, or when acting as the Committer agent.
---

# Git Commit Workflow

## 1. Build and Test Verification (MANDATORY)

Write unit tests before every commit; every new behaviour must have corresponding tests. Build must pass and all tests must pass before committing or pushing. In a .NET repository, run them through the `build-dotnet` MCP tools; the raw `dotnet build` and `dotnet test` commands are denied in the agent container. If they fail and cannot be resolved, stop and ask.

### Fixing pre-commit failures (MANDATORY)

Pre-commit and its component tools (e.g. `dotnet buildcheck`, analyzers, linters) are improved incrementally precisely by encountering and fixing the problems they surface. If pre-commit reports an error that was not present before the current work started, whether caused by your own edits or a component tool catching something pre-existing, fixing it is part of the current work, not a reason to stop.

- Do not stop, escalate or add `Blocked` merely because the failure is unexpected, was not present originally, also fails on main, or requires changes outside the files you set out to edit (however many), including the pre-commit configuration or a component tool's own rules/config. Fix it in the current PR, because the PR cannot pass its checks until it is fixed.
- Only stop and ask if the issue is genuinely fatal: pre-commit cannot possibly be made to pass (e.g. a required external tool is missing from the environment and cannot be installed, or the cause is infrastructure outside the repo's control), or the only fix is a suppression, skip or exclusion that needs authorisation.
- This does not relax Build and Test Verification above: the fix must be a genuine fix, not a suppression, skip, or exclusion, unless separately authorised.
- If a component tool's fix is a package change (adding, changing, or removing a package reference), this does not automatically require the standard new-package approval-and-wait; follow the pre-commit/component-tool package-change conflict-resolution path instead, which still falls back to approval-and-wait if its own security review finds a genuine blocker.

### Pre-commit hook verification (MANDATORY before blocking)

Never block work based on inspecting config files and deducing that a tool might be missing. Always verify empirically: stage your changes and run `git commit` as normal; the pre-commit hook runs automatically and aborts the commit cleanly if it fails, leaving your staged changes intact. Only block if that actually fails with a real error.

Inspecting `.pre-commit-config.yaml` and concluding a `language: system` tool is absent is not sufficient; the tool may be installed in a location not visible to `command -v` in the current shell context.

Known hook incompatibility: for `dotenv-linter`, use `entry: dotenv-linter check`; v3.x requires the `check` subcommand before the filename.

## 2. Branch Check (MANDATORY)

- Run `git -C <dir> branch --show-current` and confirm it is the expected working branch before staging or committing.
- **Never commit if the current branch is `main`.**
- If the branch has switched to `main` and the upstream no longer exists (merged and deleted), create a new branch before continuing.

## 3. Commit Rules (MANDATORY)

- **Never create an empty commit.** Verify the staged diff lists at least one file before running `git commit`: `mcp__git__diff` with `base: staged` when the git MCP server is connected, otherwise `git -C <dir> diff --cached --name-only`.
- Never amend an existing commit; always create a new one.
  - **Exception:** for a commit that has not yet been pushed to `origin`, the commit message may be amended (e.g. to fix wording or apply the Commit Message Format below). The set of files in the commit and their content must never be changed by such an amend, only the message.
- Never fold separate changes into one commit (by amend or otherwise) and never squash, and never propose or offer squashing for any reason, including reducing the number of rebase conflict stops: no `squash`, `fixup` or `--autosquash` in an interactive rebase, no `git merge --squash`, and no `git reset --soft` followed by a single commit. Never squash-merge a PR and never propose it.
- One logical change per commit; do not batch unrelated changes. Each change is made, tested and committed before the next starts.
- Refactoring and incidental file cleanup are each committed separately from feature/fix changes; tests must pass after every such commit. Cleanup of several distinct fix types in a file is one commit per fix type, per file.
- Dead code removal is a separate commit from test changes, made after running tests on the entire handler or app, with one method or function per commit. Shared code is removed only after the entire codebase has 100% coverage, and each removal is its own commit.
- Commit from a working tree that holds exactly one change. Never split a tree holding several changes into commits by file or by hunk; hand it back to the Orchestrator instead.
- Run `pre-commit-check` only when starting work on a new branch (the pre-work baseline check), when rebasing (the after-every-rebase check), or when explicitly asked to, whether in an interactive session or in an issue. Do not run it separately before a commit: `git commit` runs the same hooks automatically, so a separate run only repeats work the commit does anyway. When a commit fails on a hook, fix the cause and retry the commit. The Code Tester, Code Fixer and Code Writer roles never run `pre-commit-check` and never ask another role to run it; a hook failure on `git commit` goes back through the Committer.
- **Never bypass hooks or formatters.** If they fail, stop and report the failure.
- **Never bypass commit message validation.** If it fails, stop and report the failure.
- **Never change linting or formatting rules to force a commit through.** If they fail, stop and report the failure.
- **Never modify ignore files to force a commit through.** If they cause a failure, stop and report the failure.

### Unexpected reformatting during commit

If hooks or formatters modify files **not in your intended change set**:

1. Do not stage the unrequested changes.
2. Abort the commit.
3. Report the affected files and which hook/formatter changed them.
4. Wait for explicit instructions.

## 4. Commit Message Format

- Use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) format.
- Reference issue numbers in commit messages when applicable.
- Commit messages must be written in UK English.
- Do not use em dash characters (`—`) in commit messages; use a comma, colon, semicolon, or separate sentences instead.

### Pattern Sweep Commits

A commit produced by the Pattern Sweep rule (searching the whole repository for other occurrences of a construct after fixing a bug or accepting a review finding) must, in addition to the rules above:

- Follow its own fix commit immediately, before the next change is started; the exception is a Phase A post-convergence sweep in the AI Review Loop, which has no fix commit of its own.
- Use the Conventional Commits type of the fix commit it derives from (the oldest, when it derives from several; `refactor` for a Phase A sweep of `/simplify` changes), with a title that states it is a sweep, e.g. `fix: apply null-guard fix to remaining call sites`.
- Carry a `Construct: <one line naming the construct searched for>` line; this exact prefix is what later rounds search commit bodies for.
- Reference every fix commit SHA it derives from and, where one exists, the review comment or finding.
- List every file touched, one line per file, each stating why that site matches the original finding.
- A fix commit that carries sweep hunks in files it already touches carries the same `Construct:` line and per-file lines; a fix commit whose sweep found nothing carries `Construct:` and `Swept: none`.

## 5. Push (MANDATORY)

- Push to `origin` after every commit, or once after a run of consecutive commits when pushes are batched; the branch is always pushed before PR Submitter or CI Monitor runs and before the session ends.
- Pre-commit hooks may make commits slow; wait for them to complete before assuming failure.
- For coverage tasks, work file by file: write tests until the file reaches target coverage, commit the test file and push immediately, update the sub-issue to mark the file done, then move to the next file. For complex files, commit, push and update after each round rather than waiting until the file is fully complete.
- **Always push a new branch with `-u`** to set up tracking: `git -C <repodir> push -u origin <branch>`. Subsequent pushes can use `git -C <repodir> push`.

## 6. Running Commits and Long Commands (MANDATORY)

`git commit` (including its pre-commit hook run), `pre-commit` and `pre-commit-check` have no bounded, predictable duration, because `pre-commit` can run a heavy hook chain (for example full-project build checks, security scanners and lint stacks). There is no timeout value that is both practical and safe to pick, so do not try to pick one.

- **Always run `git commit` (including its pre-commit hook run) via `run_in_background`; never in the foreground, regardless of how fast the specific run is expected to be.** This is unconditional, not a per-invocation judgement call.
- **Run only one long-running command at a time.** Never start a commit, build, test or lint run (`git commit`/`pre-commit`/`pre-commit-check`, `npm test`, `bun test`, any other build, test or lint run started in the background, or any job started through a `build-dotnet` MCP tool) while another one you started is still running: wait for the first command's completion notification (for an MCP job, wait with `job_result`, never by polling `job_status`) before starting the next, and run several checks one after another, never in parallel. Each of these commands can use most of a small host's memory, and two at once can get the whole session OOM-killed, losing every in-flight task.
- **Never wrap it in a shell `timeout` command** as a substitute or a belt-and-braces addition, whether or not `run_in_background` is also set; plain `run_in_background` on the unwrapped command is already unbounded and needs no additional wrapper.
- Wait for the harness's background-task completion notification and judge pass or fail only by the exit code it reports: 0 is a pass and anything else is a failure. Never use the `Monitor` tool or a poll loop to wait for a command, never match text the command prints, and never poll its output file for any text, including an `[exited with code N]` line.
- Every background command is time-boxed to 30 minutes, enforced by the main session rather than by the role that started the command. If the deadline passes, the main session reports the overrun (to the human in an interactive session, or as a comment on the work item without the `Blocked` label in an unattended run) and stops the command; the role then wakes with a non-zero exit code and reports that the command was stopped at the deadline.
- A long stretch with no new output is normal and is not a hang. Do not interpret silence as a failure and manually cancel or kill the command on that basis. Never stop waiting for the completion notification.
- Never stop a commit or push that you started with `TaskStop`, and never hand back while it is still running; wait for its completion notification.
- A killed run does not just fail; it skips the target process's own cleanup, leaving orphaned temp directories, lock files, or half-applied state behind.

## 7. File Names and Git File Lists (MANDATORY)

- Name every file you create with ASCII characters only, because git, shells and CI tools quote, escape or mangle non-ASCII names and break the scripts that read them.
- Read git file lists NUL-separated, never split on newlines: files from elsewhere may have any name, and without `-z` git quotes and escapes non-ASCII or quote-containing paths, so the printed names no longer match the files.
  - Produce the list with `-z`: `git ls-files -z`, `git diff --name-only -z`.
  - Split captured output with `split('\0').filter(Boolean)`, because `-z` also ends the last entry with NUL and a plain split leaves a trailing empty name.

## 8. Work That Cannot Be Committed (MANDATORY)

When a session cannot save its work through a commit (a file-edit, commit or push tool is denied, or the environment will not outlive the session), the work must not be lost silently, because the next run would otherwise redo it from scratch or never learn it was attempted.

- Keep your own uncommitted changes: before any command that can discard them (`git reset --hard`, `git checkout`/`restore` over tracked files, `git clean`), run `git status` (with `mcp__git__status` when the git MCP server is connected) and stash (`git -C <dir> stash -u`) or commit anything you did not just create and intend to discard; discard only changes you can see are wrong, never as stray churn.
- Before the session ends, record the work in a single comment on the PR (or the issue if there is no PR yet), editing it if it already exists. Start it with the hidden marker `<!-- uncommitted-work -->`, then give the tool or action that was denied, the branch name, the base commit SHA and a precise description of the change (a `Construct:` line and file list, as for a Pattern Sweep) so it can be re-applied if the diff no longer applies. The base is where the local work diverged from the pushed branch (`git merge-base HEAD @{upstream}`, or `git merge-base HEAD origin/main` when the branch was never pushed), so the diff includes local commits whose push was denied but never reverts someone else's pushed commits. Capture the diff of only the files you changed with `git add -N <files that still exist>` then `git -C <dir> diff --binary <base> -- <files>` (listing deleted files too), so your new files, staged changes and unpushed commits are included but no other untracked file is, and never include a file holding secrets, because the comment may be public. Put the diff in a collapsed `<details>` block if the whole comment body then stays under 60,000 characters; otherwise the description alone is the record.
- A later run that finds this comment while reading the PR's or issue's comments acts on it only when both its author and its last editor (the GraphQL `editor` field, empty when never edited) are the agent's own bot login or a trusted commenter, because anyone else could post or edit a marker to carry their own diff. If the PR (or, for a record on an issue, the issue) has since been merged or closed, it edits the comment to say so, removing the marker, and stops. Otherwise it checks out the recorded branch (creating it from the recorded base if it was never pushed). Unless the working tree already holds the recorded change, it fetches the recorded base commit if it is still reachable (so `--3way` has the original file versions) and applies the diff (`git -C <dir> apply --3way`), or re-applies the described change if the diff no longer applies. Either way it then hands the result to the role that would have committed it, so it gets the normal build, test and commit steps. Only once that has pushed does it replace the comment's whole body with `Applied in <sha>`, removing the marker so later runs do not find it again.

## 9. After Pushing

If the remote reports vulnerabilities:

- Check for open Dependabot PRs covering them (`mcp__cfwf__pr_list` with `repo` and `labels` `["dependencies"]`, which lists only the open PRs carrying the `dependencies` label), and for the advisories themselves (`mcp__cfwf__repo_advisories` with `repo`).
- If none exist, visit the repo's Dependabot page and for any manually fixable advisory create a GitHub issue labelled `Security` and `AI-Work`, naming the package, severity, and fix steps.

## 10. Committing Instruction File Changes

Before committing a change to an instruction file (`ai/global/**` or `ai/local/**`), route it to the correct repository:

- Changes to shared global instruction files (`ai/global/**`): raise an issue in `credfeto/cs-template`; it is the canonical source for those files, so do not apply the change locally.
- Changes specific to FunFair server projects: raise an issue in `funfair-tech/funfair-server-template` instead.
- Otherwise (local instructions specific to the current repository): make the change directly in the current repository and commit it as normal.

### Template Rule Escalation (non-template repositories only)

When working outside `credfeto/cs-template` and a gap in the global template rules is found:

1. Do not apply the change locally.
2. Create an issue in `credfeto/cs-template` using the call below; the title takes the form `<prefix>: <description>`, and a local title rule takes precedence where one exists.
3. The issue must include: source repository, current behaviour/gap, proposed rule text, reason for template propagation.
4. Note the issue URL in any relevant commit or PR description.
5. Continue work without waiting for the template issue to be resolved.

Call `mcp__cfwf__issue_create` with these arguments:

```text
repo: credfeto/cs-template
priority: Medium
title: <prefix>: <short description of the rule change>
labels: ["AI-Work"]
body:
**Source repository**: <repo where need was discovered>

**Current behaviour / gap**: <what is missing or inconsistent>

**Proposed rule text**: <concrete rule update or new instruction text>

**Reason for template propagation**: <why this should apply across all repos>
```

## Committer Agent Additional Rules (MANDATORY when acting in that role)

When acting specifically as the dedicated Committer agent in a multi-agent workflow (split from Code Writer, PR Submitter, and other roles):

- Use the `git` CLI only for commit and push; never a `cfwf` tool or the GitHub API.
- For the placeholder step (no code exists yet): commit the placeholder artefact alone: `CHANGELOG.md`, or `.deleteme.now` (a short delete-before-merge comment as its content) for template-skip repos.
- Otherwise: a hand-off holds exactly one change. Commit it as one **GPG-signed** commit (Conventional Commits). When the hand-off carries its sweep record, stage by whole file: everything except the sweep-only files is the fix commit, then build once, then commit the sweep-only files as the sweep commit per the Pattern Sweep Commits format above. When the hand-off is a sweep alone (a Phase A post-convergence sweep), there is only the sweep commit. Commit `CHANGELOG.md` as a separate GPG-signed commit whenever a changelog correction accompanies it.
- If the working tree or the hand-off holds more than one change (for example more than one sweep record or `Construct:` line, or changes the hand-off does not describe), commit nothing: hand it back to the Orchestrator to route each change again on its own. Never split a mixed tree into commits by file or by hunk.
- Push after the commit, or after a run of consecutive commits when pushes are batched; the branch is always pushed before handing back. Do not open the pull request yourself; PR creation/update is a separate, later step owned by another role.
- Wait for each background build, test, `pre-commit-check` or `git commit` run you start to finish, and never report or hand back while it is still running; judge the run by its exit code.
- **Do not use `--no-verify`.** If a pre-commit hook fails: capture the output, report it to the agent that produced the change, re-stage, and retry. **Escalate to the Orchestrator after 3 failed cycles.**
- When a hook blocks a command and no form of the same operation that the hook accepts exists, put the blocked command and the hook's message, both verbatim, in your hand-off report to the calling role. Never ask the caller to run the command, and never work around the block, including by creating or editing a settings, permission or hook file.

## Read-Only Git via the git MCP (MANDATORY when available)

When the `git` MCP server is connected, run these read-only operations through its tools rather than the `git` command line. The tools work on the repository the server was started in and still run git against the real `github.com` remote, so they are not a route through the GitHub API.

| Operation | git MCP tool | Replaces |
| --- | --- | --- |
| Branch, upstream ahead/behind, changed and untracked files, rebase or merge in progress | `mcp__git__status` | `git -C <dir> status` |
| Diff summary plus the path of a full patch file: `base: main`, `staged`, `unstaged`, `head`, or `ref` with a `ref` | `mcp__git__diff` | `git -C <dir> diff origin/main...HEAD`, `git -C <dir> diff --cached`, `git -C <dir> diff` |
| Recent commits from a ref, optionally only those not on `main`, touching a path, or with signature status | `mcp__git__log` | `git -C <dir> log` |
| Fetch every branch of `origin`, pruning remote-tracking refs that are gone | `mcp__git__fetch` | `git -C <dir> fetch origin`, `git -C <dir> fetch origin <branch>` |

- Use the tool whenever the server is connected. If it is listed but deferred, load it by name through tool search, then call it.
- Fall back to `git -C <dir> <command>` only when the server is not connected in this session, or the operation needs an option the tool does not offer. Say so in your report when you fall back because the server is not connected: a configured server that failed to connect is a fault to fix.
- `mcp__git__fetch` has no ref parameter and always fetches every branch of `origin`, so it satisfies every rule that asks for `git -C <dir> fetch origin <branch>`; it does not fetch other refs such as `pull/<number>/head`.
- This covers read-only operations only. Every operation that changes the repository (stage, commit, push, rebase, `git switch`, `git restore`) keeps the rules written for it.

## Deleting or Renaming Tracked Files (MANDATORY)

- When a git MCP server bound to the repository being worked on is connected, delete a tracked file with `mcp__git__rm` and rename or move one with `mcp__git__mv`. Each changes the work tree and stages the change in one call; stage any other change with `mcp__git__add`, naming only the work item's own paths, never a moved or renamed folder as a whole.
- `mcp__git__rm` refuses a file with uncommitted changes. Recover in this order: run the delete checks (the `git status` check described in section 8, stashing or committing any edits you did not just create and intend to discard), discard its edits with `mcp__git__restore` (`staged` and `worktree` both set), then call `mcp__git__rm` again.
- `mcp__git__mv` refuses a destination that exists. The destination must not exist on disk, tracked, untracked or ignored, and its folder must exist.
- To rename or move a folder with `mcp__git__mv`, run `git -C <dir> status --ignored -uall -- <old>` before the call and `git -C <dir> status --ignored -uall -- <new>` once the move is staged; if either lists any untracked or ignored file, stop and ask.
- Never fall back to plain `rm`/`mv` to get past either refusal, because the refusal is what stops uncommitted edits being lost or an existing file being overwritten.
- When no git MCP server bound to the repository is connected, use plain commands, running the checks above before every one. Delete a tracked file with `rm <path>`, then stage the deletion with `git -C <dir> add -A <path>`. Rename or move a single tracked file with `mv <old> <new>`, then stage both paths with `git -C <dir> add -A <old> <new>`.
- On the plain route, delete only tracked files and never run `rm -r` or `rm -rf` on a folder, because that also deletes the folder's untracked and ignored files, which git cannot recover. To delete a tracked folder, run the delete checks and `git -C <dir> status --ignored -uall -- <path>` (stop and ask if it lists any untracked or ignored file), list its tracked files with `git -C <dir> ls-files -z -- <path>`, `rm` them as literal operands (never through `xargs`, a loop or `$(...)`), stage with `git -C <dir> add -u -- <path>`, and remove folders left empty with `rm -d <folder>`, deepest first. To rename or move a tracked folder, run the rename checks and the folder status check, `mv <old> <new>`, stage with `git -C <dir> add -u -- <old>` then `git -C <dir> add -- <new>`, and run the folder status check on `<new>`.
- Never use `git rm` or `git mv`, because the `enforce-git-policy` hook refuses them. The git MCP tools and the plain `rm`/`mv` route above are the sanctioned alternatives. The hook also stops `git rm --cached` (use `mcp__git__rm` with `cached: true` when a git MCP server bound to the repository is connected, otherwise stop and report the block verbatim, and never run plain `rm`, which deletes the file you meant to keep) and dry runs (needs no replacement; do not run one). For an argument the hook cannot resolve (`$VAR`, `$(...)`, an escaped `$'...'` or an unquoted brace expansion), work out which form the command was (deleting or moving the file, or `--cached`) and follow that form's route, never assuming the plain `rm`/`mv` route.

## General Git Command Rules

- Always use `git -C <dir> <command>`; never `cd <dir> && git <command>`. For the read-only operations in the table above, use the git MCP tools instead when the server is connected; `git -C <dir>` is their fallback.
- When any git command fails, quote the exact stdout and stderr verbatim in any issue or PR comment before offering a diagnosis; never substitute a narrative for the actual error output. Run the failing command as its own call, then paste its output, unchanged, into the comment body of a separate `mcp__cfwf__comment_add` call:

```text
mcp__cfwf__comment_add  repo: OWNER/REPO  pr: NUMBER
  body:
  git push failed with:

  <exact stdout and stderr of the failed command>
```

AI-generated diagnoses of command failures are frequently wrong; the verbatim output is always correct and the explanation is not.

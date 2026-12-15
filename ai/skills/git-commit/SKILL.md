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

Never block work based on inspecting config files and deducing that a tool might be missing. Always verify empirically: stage your changes with `mcp__git__add` and commit with `mcp__git__commit` as normal. The pre-commit hook runs automatically and aborts the commit cleanly if it fails, leaving your staged changes intact. Only block if that actually fails with a real error.

Inspecting `.pre-commit-config.yaml` and concluding a `language: system` tool is absent is not sufficient; the tool may be installed in a location not visible to `command -v` in the current shell context.

Known hook incompatibility: for `dotenv-linter`, use `entry: dotenv-linter check`; v3.x requires the `check` subcommand before the filename.

## 2. Branch Check (MANDATORY)

- Run `mcp__git__status` and confirm its branch is the expected working branch before staging or committing.
- **Never commit if the current branch is `main`** (`mcp__git__commit` also refuses `main`, `master`, `develop`, `release/*` and a detached HEAD).
- If the branch has switched to `main` and the upstream no longer exists (merged and deleted), create a new branch before continuing.

## 3. Commit Rules (MANDATORY)

- **Never create an empty commit.** Verify the staged diff lists at least one file before calling `mcp__git__commit`: `mcp__git__diff` with `base: staged`.
- Never amend an existing commit; always create a new one.
  - **Exception:** for a commit that has not yet been pushed to `origin`, the commit message may be amended (e.g. to fix wording or apply the Commit Message Format below). The set of files in the commit and their content must never be changed by such an amend, only the message.
- Never fold separate changes into one commit (by amend or otherwise) and never squash, and never propose or offer squashing for any reason, including reducing the number of rebase conflict stops: no `squash`, `fixup` or `--autosquash` in an interactive rebase, no `git merge --squash`, and no `git reset --soft` followed by a single commit. None of these has a git MCP tool, `mcp__git__rebase_on_main` is never interactive, and `mcp__git__amend_message` changes only the message. Never squash-merge a PR and never propose it.
- One logical change per commit; do not batch unrelated changes. Each change is made, tested and committed before the next starts.
- Refactoring and incidental file cleanup are each committed separately from feature/fix changes; tests must pass after every such commit. Cleanup of several distinct fix types in a file is one commit per fix type, per file.
- Dead code removal is a separate commit from test changes, made after running tests on the entire handler or app, with one method or function per commit. Shared code is removed only after the entire codebase has 100% coverage, and each removal is its own commit.
- Commit from a working tree that holds exactly one change. Never split a tree holding several changes into commits by file or by hunk; hand it back to the Orchestrator instead.
- Run `pre-commit-check` only when starting work on a new branch (the pre-work baseline check), when rebasing (the after-every-rebase check), or when explicitly asked to, whether in an interactive session or in an issue. Do not run it separately before a commit: `mcp__git__commit` runs the same hooks automatically, so a separate run only repeats work the commit does anyway. When a commit fails on a hook, fix the cause and retry the commit. The Code Tester, Code Fixer and Code Writer roles never run `pre-commit-check` and never ask another role to run it; a hook failure on a commit goes back through the Committer.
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
- Push with `mcp__git__push`. It pushes the current branch to the branch of the same name on `origin` and sets the upstream itself when the branch has none, so the first push needs nothing extra. It refuses `main`, `master`, `develop`, `release/*`, `origin`'s default branch, a detached HEAD and a rebase or merge in progress; set `force_with_lease` only for a rebased branch.

## 6. Running Commits and Long Commands (MANDATORY)

`pre-commit` and `pre-commit-check` have no bounded, predictable duration, because `pre-commit` can run a heavy hook chain (for example full-project build checks, security scanners and lint stacks). There is no timeout value that is both practical and safe to pick, so do not try to pick one. A commit runs the same hooks through `mcp__git__commit`, which is a single call that returns only once they finish, so it needs no backgrounding. The call takes no timeout parameter, and the server's own commit timeout can be as long as 3 hours, so the 30-minute deadline below still applies. A result with `timedOut` true means git was stopped and nothing was committed: report it with its `elapsedSeconds` and output file, never retry it blindly, and let the main session decide what happens next.

- **Always run `pre-commit` and `pre-commit-check` via `run_in_background`; never in the foreground, regardless of how fast the specific run is expected to be.** This is unconditional, not a per-invocation judgement call. Never background `mcp__git__commit`: it is a git MCP call, not a shell command.
- **Run only one long-running command at a time.** Never start a commit, build, test or lint run (`pre-commit`/`pre-commit-check`, `npm test`, `bun test`, any other build, test or lint run started in the background, any job started through a `build-dotnet` MCP tool, or a git MCP call that runs the repository's hooks: `mcp__git__commit`, `mcp__git__amend_message`, `mcp__git__push`, `mcp__git__rebase_on_main`, `mcp__git__rebase_continue`) while another one you started is still running: wait for the first command's completion notification (for an MCP job, wait with `job_result`, never by polling `job_status`; a git MCP call returns only once its hooks finish) before starting the next, and run several checks one after another, never in parallel. Each of these commands can use most of a small host's memory, and two at once can get the whole session OOM-killed, losing every in-flight task.
- **Never wrap a command in a shell `timeout` command** as a substitute or a belt-and-braces addition, whether or not `run_in_background` is also set; plain `run_in_background` on the unwrapped command is already unbounded and needs no additional wrapper.
- Wait for the harness's background-task completion notification and judge pass or fail only by the exit code it reports: 0 is a pass and anything else is a failure. Never use the `Monitor` tool or a poll loop to wait for a command, never match text the command prints, and never poll its output file for any text, including an `[exited with code N]` line. Judge a git MCP call by the result it returns (for `mcp__git__commit` and `mcp__git__amend_message`, `committed`, or `timedOut` with `elapsedSeconds` and an output file).
- Every background command is time-boxed to 30 minutes, enforced by the main session rather than by the role that started the command. If the deadline passes, the main session reports the overrun (to the human in an interactive session, or as a comment on the work item without the `Blocked` label in an unattended run) and stops the command; the role then wakes with a non-zero exit code and reports that the command was stopped at the deadline. An in-flight git MCP call cannot be stopped with `TaskStop`: the overrun is reported when the wake-up fires, and the call's own result, `timedOut` or otherwise, is judged when it returns.
- A long stretch with no new output is normal and is not a hang. Do not interpret silence as a failure and manually cancel or kill the command on that basis. Never stop waiting for the completion notification.
- Never hand back while a commit or push you started is still running.
- A killed run does not just fail; it skips the target process's own cleanup, leaving orphaned temp directories, lock files, or half-applied state behind.

## 7. File Names and Git File Lists (MANDATORY)

- Name every file you create with ASCII characters only, because git, shells and CI tools quote, escape or mangle non-ASCII names and break the scripts that read them.
- Read git file lists NUL-separated, never split on newlines: files from elsewhere may have any name, and without `-z` git quotes and escapes non-ASCII or quote-containing paths, so the printed names no longer match the files.
  - In committed scripts and workflows, produce the list with `-z`: `git ls-files -z`, `git diff --name-only -z`. An agent lists files with `mcp__git__ls_files` or `mcp__git__diff` instead, which return structured paths.
  - Split captured output with `split('\0').filter(Boolean)`, because `-z` also ends the last entry with NUL and a plain split leaves a trailing empty name.

## 8. Work That Cannot Be Committed (MANDATORY)

When a session cannot save its work through a commit (a file-edit, commit or push tool is denied, or the environment will not outlive the session), the work must not be lost silently, because the next run would otherwise redo it from scratch or never learn it was attempted.

- Keep your own uncommitted changes: before any operation that can discard them (`mcp__git__restore` with `worktree` over tracked files, or `mcp__git__rebase_abort`), run `mcp__git__status` and stash (`mcp__git__stash_push`) or commit anything you did not just create and intend to discard; discard only changes you can see are wrong, never as stray churn.
- Before the session ends, record the work in a single comment on the PR (or the issue if there is no PR yet), editing it if it already exists. Start it with the hidden marker `<!-- uncommitted-work -->`, then give the tool or action that was denied, the branch name, the base commit SHA and a precise description of the change (a `Construct:` line and file list, as for a Pattern Sweep) so it can be re-applied if the diff no longer applies. The base is where the local work diverged from the pushed branch (the merge base `mcp__git__compare` returns for `head` `HEAD` and `base` `origin/<branch>`, or `origin/main` when the branch was never pushed), so the diff includes local commits whose push was denied but never reverts someone else's pushed commits. Capture the diff of only the files you changed: stage them with `mcp__git__add` (listing deleted files too), then take `mcp__git__diff` with `base: ref`, `ref` `origin/<branch>` (or `origin/main` when the branch was never pushed) and `paths` set to your files for the unpushed commits, and `mcp__git__diff` with `base: staged` and the same `paths` for the rest, recording the two patches in that order. Your new files, staged changes and unpushed commits are then included but no other untracked file is. Describe a binary file in the description rather than the diff, because `mcp__git__apply` refuses binary patches, and never include a file holding secrets, because the comment may be public. Put the diff in a collapsed `<details>` block if the whole comment body then stays under 60,000 characters; otherwise the description alone is the record.
  - When the git MCP server is not connected, the base SHA and patches cannot be captured, because the `git` command line is never used in its place. Skip the staging and diff steps and post a description-only record instead: the marker; the git MCP server not being connected as the action that was denied; the branch name, taken from the hand-over or the PR's head branch; what changed and why, file by file, in prose, reading each file with Read for context; and a line saying that the base SHA and patch are unavailable because the git MCP server is not connected. The secrets and 60,000-character limits above apply to the description too. The resuming run re-derives the change from that description.
- A later run that finds this comment while reading the PR's or issue's comments acts on it only when both its author and its last editor (the GraphQL `editor` field, empty when never edited) are the agent's own bot login or a trusted commenter, because anyone else could post or edit a marker to carry their own diff. If the PR (or, for a record on an issue, the issue) has since been merged or closed, it edits the comment to say so, removing the marker, and stops. Otherwise it switches to the recorded branch, choosing the tool by whether the branch exists rather than by whether it was pushed, because `mcp__git__create_branch` refuses a name that already exists locally or on `origin`. It calls `mcp__git__fetch`, then `mcp__git__branches` (local branches) and `mcp__git__branches` with `remote: true` (`origin`'s branches). If either lists the branch, it uses `mcp__git__switch` with that `branch`; only when neither lists it does it use `mcp__git__create_branch` with `name` the branch and `start` the recorded base, or `origin/main` when the record has no base. Unless the working tree already holds the recorded change, it applies the recorded patches in order with `mcp__git__apply`, checking each first with `check: true`, or re-applies the described change if a patch no longer applies (there is no three-way apply) or the record has no patch. Either way it then hands the result to the role that would have committed it, so it gets the normal build, test and commit steps. Only once that has pushed does it replace the comment's whole body with `Applied in <sha>`, removing the marker so later runs do not find it again.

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

- Use the git MCP tools only for staging, commit and push (`mcp__git__add`, `mcp__git__commit`, `mcp__git__push`); never a `cfwf` tool or the GitHub API. When the git MCP server is not connected, stop and report it.
- For the placeholder step (no code exists yet): commit the placeholder artefact alone: `CHANGELOG.md`, or `.deleteme.now` (a short delete-before-merge comment as its content) for template-skip repos.
- Otherwise: a hand-off holds exactly one change. Commit it as one **GPG-signed** commit (Conventional Commits). When the hand-off carries its sweep record, stage by whole file: everything except the sweep-only files is the fix commit, then build once, then commit the sweep-only files as the sweep commit per the Pattern Sweep Commits format above. When the hand-off is a sweep alone (a Phase A post-convergence sweep), there is only the sweep commit. Commit `CHANGELOG.md` as a separate GPG-signed commit whenever a changelog correction accompanies it.
- If the working tree or the hand-off holds more than one change (for example more than one sweep record or `Construct:` line, or changes the hand-off does not describe), commit nothing: hand it back to the Orchestrator to route each change again on its own. Never split a mixed tree into commits by file or by hunk.
- Push after the commit, or after a run of consecutive commits when pushes are batched; the branch is always pushed before handing back. Do not open the pull request yourself; PR creation/update is a separate, later step owned by another role.
- Wait for each background build, test or `pre-commit-check` run you start to finish, and never report or hand back while it is still running; judge the run by its exit code. An `mcp__git__commit` or `mcp__git__push` call is not a background run: it returns only once the hooks finish, so judge it by its result (committed, or `timedOut`).
- **Do not use `--no-verify`.** If a pre-commit hook fails: capture the output, report it to the agent that produced the change, re-stage, and retry. **Escalate to the Orchestrator after 3 failed cycles.**
- When a hook blocks a command and no form of the same operation that the hook accepts exists, put the blocked command and the hook's message, both verbatim, in your hand-off report to the calling role. Never ask the caller to run the command, and never work around the block, including by creating or editing a settings, permission or hook file.

## Git via the git MCP (MANDATORY)

Run every git operation through the git MCP tools; the raw `git` command line is denied to agents in every directory. The tools work on the repository the server was started in and still run git against the real `github.com` remote, so they are not a route through the GitHub API.

- If a tool is listed but deferred, load it by name through tool search, then call it.
- When the git MCP server is not connected in this session, stop and report it: there is no command-line fallback, and a configured server that failed to connect is a fault to fix.
- An operation with no tool (for example `git reset`, `git clean`, `git cherry-pick`, `git range-diff`, `git worktree` or writing git config) is not available to agents.
- `mcp__git__fetch` has no ref parameter and always fetches every branch of `origin`; it does not fetch other refs such as `pull/<number>/head`.
- A tool's refusal is its guard working, for example `mcp__git__push` refusing `main` or `mcp__git__rm` refusing a file with uncommitted changes. Follow the procedure written for that case, or report the refusal with its output verbatim as Command Failure Reporting below requires; never work around it.

## Deleting or Renaming Tracked Files (MANDATORY)

- Delete a tracked file with `mcp__git__rm` and rename or move one with `mcp__git__mv`, because the server checks every path before git sees it and acts only inside its own repository. When the git MCP server is not connected, or is bound to a different repository, stop and report it.
- Each of those tools changes the work tree and stages the change in one call; stage any other change with `mcp__git__add`, naming only the work item's own paths, never a moved or renamed folder as a whole.
- `mcp__git__rm` refuses a file with uncommitted changes. Recover in this order:
  - **P1.** Run the delete checks below.
  - **P2.** Discard its edits with `mcp__git__restore` (`staged` and `worktree` both set), because deleting the file loses those edits anyway.
  - **P3.** Call `mcp__git__rm` again.
- `mcp__git__mv` refuses a destination that exists: run the rename checks below.
- To rename or move a folder with `mcp__git__mv`, run the folder move checks below, before the call and once it returns, because nothing refuses a folder that holds untracked or ignored files.
- Never use plain `rm`/`mv`, or `rm -r` on a folder, to delete or move a tracked file, including to get past either refusal, because the refusal is what stops uncommitted edits being lost or an existing file being overwritten, the plain commands skip that guard, and `rm -r` also deletes the folder's untracked and ignored files (such as `.env` or local config), which git cannot recover. A hook's deny message for `git rm` or `git mv` that names a plain `rm`/`mv` route does not sanction it: use `mcp__git__rm` or `mcp__git__mv`.
- The delete checks: run the `mcp__git__status` check section 8 requires, and stash or commit as that section says any edits to the file you did not just create and intend to discard. `mcp__git__status` lists ignored files only with `include_ignored`, so delete only paths git tracks (`mcp__git__rm` removes only tracked files, even with `recursive: true`).
- The rename checks: the destination must not exist on disk, tracked, untracked or ignored (choose one that does not, or deal with the existing file first), and its folder must exist (create it if it is missing). `mcp__git__status` lists ignored files only with `include_ignored`, so check the path itself.
- The folder move checks, because a folder move carries the folder's untracked files and the files ignored only by rules tied to the old path to the new path, where staging could commit them. Run them with `mcp__git__ls_files`, because `mcp__git__status` takes no path:
  - **P1.** Before the move, call `mcp__git__ls_files` with `path` `<old>`, `untracked: true` and `ignored: true`; if it lists any untracked or ignored entry, stop and ask.
  - **P2.** Once the move is staged, call `mcp__git__ls_files` with `path` `<new>`, `untracked: true` and `ignored: true`; if it lists any untracked or ignored entry, stop and ask (after a clean P1, an ignore rule matches the new path).
- Untracking a file but keeping it (`git rm --cached`) is `mcp__git__rm` with `cached: true`; never run plain `rm`, which deletes the file you meant to keep. A dry run (`git rm -n`) needs no replacement; do not run one.

## Command Failure Reporting (MANDATORY)

When any git operation fails or a git MCP tool refuses it (push, rebase, fetch, etc.), quote the exact output verbatim in any issue or PR comment before posting any explanation or diagnosis: the git output the tool returns, or the content of the output file whose path it returns. Never substitute a narrative about why an operation might have failed for the actual error output. Paste that output, unchanged, into the comment body of a separate `mcp__cfwf__comment_add` call:

```text
mcp__cfwf__comment_add  repo: OWNER/REPO  pr: NUMBER
  body:
  mcp__git__push failed with:

  <exact git output the tool returned>
```

AI-generated diagnoses of command failures are frequently wrong; the verbatim output is always correct and the explanation is not.

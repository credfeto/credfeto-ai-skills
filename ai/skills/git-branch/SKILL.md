---
name: credfeto-git-branch
description: Create, name, and maintain git branches, covering branching rules, git safety checks before destructive or worktree operations, Conventional Commits-style branch naming, rebasing against main, resuming interrupted work, and resolving version conflicts in dependency manifests during merges/rebases. Use when starting new work, creating a branch, resuming work on an existing branch, rebasing, switching branches, or resolving merge conflicts.
---

# Git Branching Workflow

## Branching Rules

- All new work must be in a branch; **never commit directly to `main`**.
- Ensure `main` is up-to-date with `origin` before starting.
- Continue in the same branch until the task changes.
- Before continuing work on an existing branch, check if `origin/main` has advanced; if so, rebase first.
- Only one active branch or open PR per user per repository at a time; do not create another until the current one is merged and closed.
- **Before blocking new work** because of an existing PR: always verify its current state with `cfwf pr view --repo <owner/repo> --pr <number> --field state --field merged-at`; never rely on conversation memory. A PR that was open earlier in the session may have since been merged.
- Always use `git -C <dir> <command>`; never `cd <dir> && git <command>`. For the read-only operations in Read-Only Git via the git MCP below, use the git MCP tools instead when the server is connected; `git -C <dir>` is their fallback.
- Memory file updates (the instruction files) must always be committed on a branch, never directly to `main`:
  - If the update is related to a code change, commit it on the same branch as that code change.
  - For purely administrative updates (for example reorganising or correcting existing instructions), create a dedicated branch.

## Pre-Commit Branch Check

- Run `git -C <dir> branch --show-current` and confirm it is the expected working branch before staging or committing.
- Never commit if the current branch is `main`.
- If the branch has switched to `main` and the upstream no longer exists (merged and deleted), create a new branch before continuing.

## Destructive Commands (MANDATORY)

Before any command that can discard uncommitted work (`git reset --hard`, `git checkout`/`restore` over tracked files, `git clean`), run `git status` first (with `mcp__git__status` when the git MCP server is connected). If it shows uncommitted changes you did not just create and intend to discard, stash them (`git -C <dir> stash -u`, `-u` to include untracked files) or commit them before proceeding. Running the destructive command directly on the assumption the tree is clean, without checking, silently discards any uncommitted work that is there; the check costs one command and is never skippable "because it should be clean".

## Read-Only Git via the git MCP (MANDATORY when available)

When the `git` MCP server is connected, run these read-only operations through its tools rather than the `git` command line. The tools work on the repository the server was started in and still run git against the real `github.com` remote, so they are not a route through the GitHub API.

| Operation | git MCP tool | Replaces |
| --- | --- | --- |
| Branch, upstream ahead/behind, changed and untracked files, rebase or merge in progress | `mcp__git__status` | `git -C <dir> status` |
| Diff summary plus the path of a full patch file: `base: main`, `staged`, `unstaged`, `head`, or `ref` with a `ref` | `mcp__git__diff` | `git -C <dir> diff origin/main...HEAD`, `git -C <dir> diff --cached`, `git -C <dir> diff` |
| Recent commits from a ref, optionally only those not on `main`, touching a path, or with signature status | `mcp__git__log` | `git -C <dir> log` |
| Fetch every branch of `origin`, pruning remote-tracking refs that are gone | `mcp__git__fetch` | `git -C <dir> fetch origin`, `git -C <dir> fetch origin <branch>` |

- Use the tool whenever the server is connected. If it is listed but deferred, load it by name through tool search, then call it.
- Fall back to `git -C <dir> <command>` only when the server is not connected in this session, or the operation needs an option the tool does not offer (for example `git -C <dir> fetch --all --prune` in Deleting Local Branches, which needs every remote, and `git -C <dir> fetch origin pull/<number>/head` in Reviewing a PR Locally, which needs a ref outside `origin`'s branches and the `FETCH_HEAD` it leaves). Say so in your report when you fall back because the server is not connected.
- `mcp__git__fetch` has no ref parameter and always fetches every branch of `origin`, so it satisfies every rule that asks for `git -C <dir> fetch origin <branch>` (including `main`); it updates `origin/main` and `origin/<branch>` together. It does not fetch other refs such as `pull/<number>/head`.
- This covers read-only operations only. Every operation that changes the repository (stage, commit, push, rebase, `git switch`, `git restore`) keeps the rules written for it.

## Avoid `git worktree`

- Do not use `git worktree` or the native `EnterWorktree` tool to create additional working trees for a repo.
- Switch branches in the existing working directory (`git -C <dir> checkout <branch>` / `git -C <dir> switch <branch>`) instead.

## Reviewing a PR Locally

Check a PR out with git, because commit, push and fetch always go through git (the `git` CLI, or the git MCP tools for a fetch) against the real `github.com` remote. Run each step as its own command:

- For a review that makes no commits: `git -C <dir> fetch origin pull/<number>/head`, then `git -C <dir> switch --detach FETCH_HEAD`, run back to back so that no other fetch rewrites `FETCH_HEAD` in between. This checks out the PR head with no local branch, so nothing is left to delete, and it works for a fork PR too. When the review is done, switch back to the branch being worked on (`git -C <dir> switch <branch>`), so that later commits are not made on a detached HEAD.
- To add commits to a same-repository PR: fetch the head branch (`mcp__git__fetch` when the git MCP server is connected, otherwise `git -C <dir> fetch origin <headRefName>`), then `git -C <dir> switch <headRefName>`, using the head branch name shown on the PR, then `git -C <dir> merge --ff-only origin/<headRefName>`. The merge is needed because a local branch that already exists can be behind the PR's current head; if it cannot fast-forward, stop and report it. Never create a separate review branch, because the head branch already exists and a copy only leaves a branch that later needs cleaning up.

A fork PR's commits live on the fork, so it can be reviewed detached but commits cannot be pushed to it through `origin`.

## Deleting Local Branches

An agent may delete a local branch without asking only when all of these hold:

- After `git -C <dir> fetch --all --prune` has succeeded, `git -C <dir> rev-list <branch> --not --remotes`, run as a separate command, prints nothing, so every commit on the branch is on some remote-tracking branch and nothing is lost by deleting it. Use `--all` because `--not --remotes` trusts the remote-tracking refs of every remote, while a fetch without it refreshes only the default remote. Use `--prune` because a fetch without it keeps the remote-tracking ref of a remote branch that has since been deleted, and that stale ref would make commits that are no longer on any remote look safe. Pass it explicitly even on a machine that sets `fetch.prune`, because the rule cannot rely on local git configuration.
- If `git -C <dir> fetch --all --prune` exits non-zero (for example because one stale or unreachable remote makes `--all` fail), do not delete any branch. Keep every branch and report the fetch failure output verbatim, so the human can fix or remove the broken remote. Do not retry with a narrower fetch (a single remote, or without `--all`), because that would bypass the check.
- The branch is not checked out in any worktree, including one a human created (`git -C <dir> worktree list`).
- It is not `main`, `master`, `develop` or `release/*`.

Then delete it with `git -C <dir> branch -d <branch>`; never use `-D`. `-d` checks the branch against its upstream, or against HEAD when it has none, so it can refuse a branch that passed the `rev-list` check. If it refuses, keep the branch and report it rather than setting an upstream or forcing the deletion. Deleting a remote branch, or a local branch that fails any of these checks, still needs human approval.

## Branch Naming

Format: `<type>/<name>` (mirroring Conventional Commits types):

- `feature/add-user-auth`
- `fix/null-pointer-on-login`
- `chore/update-dependencies`
- `refactor/simplify-payment-flow`

Include the issue number when applicable: `fix/123-null-pointer-on-login`.

For branches fixing multiple issues, reference each issue number in the individual commit message bodies.

## Before Creating a Branch

Check for existing work (MANDATORY):

1. Run `cfwf pr list --repo <owner/repo>`, which lists every open PR, whoever authored it.
2. Check branch names in all open PRs, not just PR authors. If any open PR's head branch name contains the issue number, that is prior work; resume it instead of creating a new branch.
3. For any PR authored by `app/github-actions` (github is configured to auto-create PRs from pushed branches; these appear bot-authored but the commits are yours), verify the commit authors before taking ownership: `cfwf pr view --repo <owner/repo> --pr <n> --field commit-authors`. If **all commits** are from your account, take ownership rather than duplicating work: update the title/body to match the proper format, add yourself as assignee, and treat it as your active PR. Never assign yourself to a dependency-update PR (branch `depends/…` or `dependabot/…`) and never change its assignees, even when it carries your commit: a maintainer adopts it by being its assignee, which already makes it yours to work. If commits are from multiple authors (e.g. you plus a human or Copilot), do **not** take over; leave the PR as-is.
4. Do **not** create a new branch or PR for the same issue; that would be duplicate work. If a duplicate pair already exists (a bot-created PR and one you authored yourself, for the same issue or branch): keep whichever has the more complete body and later review activity, and close the other with a comment explaining which PR supersedes it.
5. This only catches work that already has an open PR. A branch may have been pushed and then abandoned before a PR was ever opened (e.g. a prior session died mid-task), so also check for a matching branch directly, using the `<type>/<issue-number>-<name>` naming convention above:

   ```bash
   git -C <dir> ls-remote --heads origin "*/<issue-number>-*"
   ```

   - No match: branch fresh from `main` as normal.
   - Match found: fetch it (`mcp__git__fetch` when the git MCP server is connected) and compare against `main`:

     ```bash
     git -C <dir> fetch origin <branch>
     git -C <dir> rev-list --count origin/main..origin/<branch>
     ```

     - `0` (not ahead of `main`): branch fresh from `main` as normal.
     - `>0`: check it out and continue from there instead of branching again, rebasing first (see Rebasing below) if `origin/main` has advanced.

## Resuming Interrupted Work

When resuming work after an interruption:

- Check the status of existing issues and branches; skip merged branches.
- Check the PR or issue for an `<!-- uncommitted-work -->` comment and act on it only when both its author and its last editor are the agent's own bot login or a trusted commenter. If the PR (or issue) has since been merged or closed, edit the comment to say so, removing the marker, and stop. Otherwise check out the recorded branch (creating it from the recorded base if it was never pushed); unless the working tree already holds the recorded change, fetch the recorded base commit if it is still reachable (so `--3way` has the original file versions) and apply the recorded diff (`git -C <dir> apply --3way`), or re-apply the described change if the diff no longer applies. Hand the result to the role that would have committed it so it gets the normal build, test and commit steps, and only once that has pushed replace the comment's whole body with `Applied in <sha>`.
- For unmerged branches, decide whether to continue or delete and recreate.
- Update the top-level issue with current status and next steps before resuming.

## Pushing Branches

- **Always push a new branch with `-u`**: `git -C <repodir> push -u origin <branch>`.
- Subsequent pushes on a tracked branch can use `git -C <repodir> push`.
- Never push without `-u` on the first push; without it the branch has no upstream and later `git push`/`git pull` commands will fail.

## Rebasing (Pre-Work Baseline Check)

If already on the correct, existing work branch for this task (i.e. resuming work rather than branching fresh from `main`), bring it up to date as three distinct, ordered steps:

1. **Fetch**: `mcp__git__fetch` when the git MCP server is connected, otherwise `git -C <repodir> fetch origin main`; always fetch first, regardless of whether a rebase turns out to be needed.
2. **Check**: `git -C <repodir> rev-list --count HEAD..origin/main`; a non-zero count means `origin/main` has advanced and a rebase is needed.
3. **Rebase**: only if step 2 found new commits, rebase onto `origin/main` now, following [Resolving Version Conflicts When Merging or Rebasing](#resolving-version-conflicts-when-merging-or-rebasing) below and, when the branch has already been pushed, [Force-Pushing a Rebased Branch](#force-pushing-a-rebased-branch-mandatory) below, then run the After Every Rebase check below. If that procedure performed a rebase, it already ran `pre-commit-check` as its final step, and that satisfies the pre-work baseline gate too; do not run it again for that purpose.

A branch just created fresh from an up-to-date `main` doesn't need this; it starts current by construction.

Whenever rebasing from `main`, take the current branch's changes, but merge the changes in from `main` into the current fileset.

### No Squashing (MANDATORY)

Never squash commits, and never propose or offer squashing, for any reason, including reducing the number of rebase conflict stops or tidying the history. Every commit is kept and replayed individually.

1. Never combine commits: no `squash`, `fixup` or `--autosquash` in an interactive rebase, no `git merge --squash`, and no `git reset --soft` followed by a single commit.
2. Never use `git commit --amend` to fold separate changes into one commit.
3. Never squash-merge a PR, and never propose it.
4. A plain rebase that replays every commit unchanged remains allowed, under Force-Pushing a Rebased Branch below. Resolve each conflict stop as it comes; never offer squashing as a shortcut.

### After Every Rebase (MANDATORY)

A rebase pulls in unknown content from `origin/main` (other people's commits, plus any conflict resolutions), so every rebase, of any form and for any reason, leaves the branch unverified until this check passes. It applies to every rebase in a session, not only the first one. The dedicated Rebase Agent does not run it itself, so the Orchestrator runs it as the Post-Rebase Check once the rebase is complete, or the role that performed the rebase directly runs it itself. The Orchestrator never implements directly, so it hands every fix, commit and push to the review-fix route (Code Fixer, Code Tester, Committer, PR Submitter, CI Monitor) rather than editing files itself.

1. Run the build and tests (in a .NET repository through the `build-dotnet` MCP tools, because the raw `dotnet build` and `dotnet test` commands are denied in the agent container), then run `pre-commit-check` against all tracked files, in the background, waiting for it to finish and judging it by its exit code before continuing.
2. Fix every issue it reports, including issues that were already present before the rebase, because it covers the whole repository. Re-run `pre-commit-check` after each round of fixes and repeat until it reports no issues. Do not continue with any other work while issues remain, and do not suppress or weaken a check to make it pass.
3. Commit each fix as its own commit on the current branch, separate from the rebase and from fixes to other constructs. If the check only auto-fixes files (for example trailing whitespace) with everything else passing, commit those fixes on the current branch in their own commit.
4. Only for an issue where pre-commit cannot possibly be made to pass (for example a required external tool is missing from the environment and cannot be installed, the cause is infrastructure outside the repo's control, or the only fix is a suppression, skip or exclusion that needs authorisation): comment on the issue/PR with the verbatim output and label it `Blocked`. Difficulty is not a reason to escalate.
5. No coverage re-baseline step is needed: the AI Coverage phase always reads `COVERAGE.md` live from `origin/main`, so a rebase alone cannot make it stale. If the rebase itself produces a conflict in `COVERAGE.md`, do not hand-merge the numbers.

## Force-Pushing a Rebased Branch (MANDATORY)

Rebasing a pushed branch rewrites its history, so pushing it needs a force-push. That is allowed only for a pure rebase that passes every check below, because a force-push to a shared branch, or over commits someone else pushed, destroys their work. This applies to every role that rebases a pushed branch, including the Rebase Agent.

1. Before rebasing, refuse `main`, `master`, `develop`, `release/*` and any other shared branch: only a personal feature or topic branch may be rebased and force-pushed.
2. Before rebasing, fetch the branch (`mcp__git__fetch` when the git MCP server is connected, otherwise `git -C <repodir> fetch origin <branch>`) and confirm that local HEAD equals remote HEAD: `git -C <repodir> rev-parse refs/heads/<branch>` must print the same SHA as `git -C <repodir> rev-parse refs/remotes/origin/<branch>`, because a difference means the local branch is not what was pushed, so the force-push would not be a pure rebase of the remote branch and could drop commits pushed from elsewhere.
3. Push with `git -C <repodir> push --force-with-lease origin <branch>` only. Never use plain `--force` (or `-f`), because only the lease refuses to overwrite commits pushed since the fetch.
4. If any check above fails, or the push is rejected, stop and ask the human, quoting the output verbatim as Command Failure Reporting below requires. Do not retry the push and do not fall back to plain `--force`.

## Resolving Version Conflicts When Merging or Rebasing

When a merge or rebase produces conflicting versions of the same package, action, or runtime (both branches changed the version), resolve each conflicting entry individually; **never take a whole file wholesale from one side**.

This applies to every version-bearing file, including:

- Dependency manifests: `.csproj`, `Directory.Packages.props`, `packages.config`, `package.json`, `requirements.txt`
- GitHub Actions `uses:` version pins in workflows and composite actions
- Runtime and tool versions: .NET SDK (`global.json`), `dotnet-tools.json`, Node.js (`.nvmrc`, `engines`, `setup-node` versions), Python (`.python-version`, `setup-python` versions), and similar

Rules:

1. Take the **latest** of the candidate versions.
2. **Stable-over-pre-release exception**: if one candidate is a stable (release) version and the other is a pre-release (alpha/beta/rc/preview/dev build, etc.), take the stable candidate even if the pre-release has a nominally higher version number. Only take a pre-release if every candidate is a pre-release, in which case take the latest of them.
3. **Security exception**: if the latest candidate is known to be less secure than another candidate (e.g. it has a published security advisory that the other does not), take the most recent candidate that is not affected.
4. Never resolve by downgrading below every candidate, and never invent a version that appears on neither side.
5. Lock files (`package-lock.json` and similar): do not hand-merge; resolve the manifest first, then regenerate the lock file with the package manager.
6. After the merge or rebase completes, run the build and tests. If the chosen version broke the build (API changes, removed features), fix the breakage on the same branch as part of the merge work; do not downgrade to avoid the fix. When acting as the dedicated Rebase Agent, report a build break to the Orchestrator instead of fixing it directly; fixing build breakage is not the Rebase Agent's job.

### No Confirmation Needed When the Algorithm Resolves the Conflict

Rules 1-5 above are a complete, deterministic algorithm: for every conflicting entry there is exactly one correct resolution (the latest candidate, the stable candidate, or the security-exception candidate). Apply it and continue; do not stop a merge or rebase to ask for confirmation on a conflict this algorithm resolves unambiguously, and do not post a PR/issue comment asking someone to confirm the choice.

Only stop and ask when a conflict genuinely falls outside the algorithm, for example:

- The same package is bumped to two different, unrelated versions on both sides and there is no clear "latest" (e.g. divergent major versions).
- A security trade-off with no candidate that is both latest and unaffected.

## Rebase Agent Scope (MANDATORY when acting in that role)

- Never squash or fixup commits, and never offer squashing to reduce conflict stops; replay every commit, per No Squashing above.
- Rebase the named branch onto `origin/main`, only after the pre-rebase checks in Force-Pushing a Rebased Branch above pass: refuse `main`, `master`, `develop`, `release/*` and any other shared branch, and confirm `refs/heads/<branch>` equals `refs/remotes/origin/<branch>` after fetching. If either check fails, stop and ask; do not rebase.
- `CHANGELOG.md` conflicts: keep the entries from both sides.
- Report to the Orchestrator whether the PR's own diff changed across the rebase (compare the PR's own changes before and after, with `git range-diff <old-base>..<old-head> <new-base>..<new-head>` or by comparing `git diff <merge-base>..<head>` for the PR's files) and whether any conflicts were resolved, so it can decide between carrying the earlier review forward and re-running the review loop.
- If the branch has an open PR, take it back before force-pushing with `cfwf pr take-back --repo <owner/repo> --pr <number> --body-file <file|->`, with a body saying why (the rebase about to be pushed), because a rebase changes the head, so the rebased commit is unreviewed and GitHub could otherwise merge it as soon as its checks pass, before the AI Review Loop reviews it. It turns auto-merge off first, then converts the PR to draft, moves the board to **Development** and posts the body as a comment. The order matters: converting to draft alone is not enough, because GitHub does not turn auto-merge off when a PR becomes a draft. Never do these steps separately.
- Force-push with `--force-with-lease` only, never plain `--force`, and only after all conflicts are resolved. If the push is rejected, stop and ask, with no retry and no fallback to plain `--force`.
- When a hook blocks a command and no form of the same operation that the hook accepts exists, put the blocked command and the hook's message, both verbatim, in your hand-off report to the calling role. Never ask the caller to run the command, and never work around the block, including by creating or editing a settings, permission or hook file.
- Never start a long-running command (such as a build or test run) while another one you started is still running; wait for the first command's completion notification before starting the next.
- Any other conflict, i.e. one outside the deterministic algorithm above: report verbatim to Orchestrator; do not resolve it yourself.
- Do not run `pre-commit-check` or fix what it reports: that is the After Every Rebase check above, which the Orchestrator runs once this role returns, because this role is mechanical and must not interpret or fix failures.

## Command Failure Reporting

When any git command fails (push, rebase, fetch, etc.), quote the exact stdout and stderr output verbatim in any issue or PR comment before posting any explanation or diagnosis.

Run the failing command as its own call, then paste its output, unchanged, into the comment body as a separate call. Quote the heredoc delimiter (`'COMMENT'`) so the shell does not expand `$` or backticks that appear in the pasted output:

```bash
cfwf comment add --repo OWNER/REPO --pr NUMBER --body-file - <<'COMMENT'
git push failed with:

<exact stdout and stderr of the failed command>
COMMENT
```

AI-generated diagnoses of command failures are frequently wrong; the verbatim output is always correct.

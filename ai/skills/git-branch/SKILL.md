---
name: credfeto-git-branch
description: Create, name, and maintain git branches through the git MCP tools, covering branching rules, git safety checks before destructive or worktree operations, Conventional Commits-style branch naming, rebasing against main, resuming interrupted work, and resolving version conflicts in dependency manifests during merges/rebases. Use when starting new work, creating a branch, resuming work on an existing branch, rebasing, switching branches, or resolving merge conflicts.
---

# Git Branching Workflow

## Git via the git MCP (MANDATORY)

Run every git operation through the `git` MCP server's tools (`mcp__git__*`). The raw `git` command line is denied to agents in every directory, so there is no fallback to it. The tools work on the repository the server was started in, take structured input that is checked before git runs, and need no shell quoting or directory option. They still run git against the real `github.com` remote, so they are not a route through the GitHub API.

| Operation | git MCP tool |
| --- | --- |
| Branch, upstream ahead/behind, changed and untracked files (`include_ignored` adds ignored ones), rebase or merge in progress | `mcp__git__status` |
| Diff summary plus the path of a full patch file: `base: main` for the branch since it left `origin/main`, `staged`, `unstaged`, `head`, or `ref` with a `ref`; `paths` limits it | `mcp__git__diff` |
| Recent commits from a ref, optionally only those not on `main`, touching a path, or with signature status | `mcp__git__log` |
| Fetch every branch of `origin`, pruning remote-tracking refs that are gone | `mcp__git__fetch` |
| A file's content at a ref | `mcp__git__show_file` |
| A commit's details and changed files, with the full patch in a file | `mcp__git__show_commit` |
| The SHA a ref points at | `mcp__git__rev_parse` |
| How far two refs are ahead of and behind each other, their merge base, and whether one is merged | `mcp__git__compare` |
| Local or `origin` remote-tracking branches with ahead/behind counts, optionally only those for one issue number | `mcp__git__branches` |
| Tracked files under a folder, optionally with untracked and ignored ones | `mcp__git__ls_files` |
| The entries in a folder at a ref | `mcp__git__ls_tree` |
| Search tracked files, or the files at a ref | `mcp__git__grep` |
| Commit identity and signing settings | `mcp__git__identity` |
| Host, owner and name of `origin` | `mcp__git__origin` |
| Branches on `origin` without fetching (one exact name, or all) | `mcp__git__ls_remote` |
| Stage named paths or every change | `mcp__git__add` |
| Restore paths in the index, the work tree or both, from the index, `HEAD` or a `source` ref | `mcp__git__restore` |
| Delete or untrack a tracked file or folder | `mcp__git__rm` |
| Move or rename a tracked file or folder | `mcp__git__mv` |
| Apply a text patch, or only check that it applies | `mcp__git__apply` |
| Commit what is staged, signed, running the hooks | `mcp__git__commit` |
| Replace the message of an unpushed `HEAD` | `mcp__git__amend_message` |
| Push the current branch to `origin`, setting the upstream; `force_with_lease` for a rebased branch | `mcp__git__push` |
| Switch to an existing local branch, or create one tracking `origin`'s branch of that name | `mcp__git__switch` |
| Create a branch (from `origin/main` by default) and switch to it | `mcp__git__create_branch` |
| Check out a PR's head, detached | `mcp__git__switch_to_pr` |
| Fast-forward the current branch to its upstream | `mcp__git__fast_forward` |
| Delete a fully pushed and merged local branch (only when `origin` is the only remote, otherwise ask): `mcp__git__fetch`, then `mcp__git__delete_branch` only if the fetch succeeded | `mcp__git__fetch`, `mcp__git__delete_branch` |
| Rebase the current branch onto `origin/main` | `mcp__git__rebase_on_main` |
| Continue a rebase once its conflicts are resolved and staged | `mcp__git__rebase_continue` |
| Abort a rebase | `mcp__git__rebase_abort` |
| Stash changes, untracked files included by default | `mcp__git__stash_push` |
| List, show or pop stash entries | `mcp__git__stash_list`, `mcp__git__stash_show`, `mcp__git__stash_pop` |

- **P1.** Use the tool for every git operation. If it is listed but deferred, load it by name through tool search, then call it.
- **P2.** If the git MCP server is not connected in this session, or its server instructions name a different repository from the one being worked on, stop and report that the git MCP server is not connected (or is bound to another repository). Never run the `git` command line instead. A configured server that failed to connect is a fault to fix, not a missing capability.
- **P3.** An operation no tool covers is not available to agents, for example `git reset`, `git clean`, `git cherry-pick`, a merge that is not a fast-forward, `git range-diff`, `git worktree`, a `git config` write, fetching a remote other than `origin`, and deleting a remote branch. Stop and report it, naming the operation, and leave it to the human; never get the same effect another way.
- **P4.** `mcp__git__fetch` has no ref parameter and always fetches every branch of `origin`, so it satisfies every rule that asks for a fetch of `origin/<branch>` (including `main`); it updates `origin/main` and `origin/<branch>` together. It does not fetch other refs: use `mcp__git__switch_to_pr` for a PR's head.
- **P5.** A tool's refusal is its guard working, for example `mcp__git__push` refusing `main` or `mcp__git__rm` refusing a file with uncommitted changes. Follow the procedure written for that case, or report the refusal with its output verbatim as Command Failure Reporting below requires; never work around it.
- **P6.** Where a tool lists at most 200 entries, it writes the full list to a file and returns that file's path when there are more: read that file rather than treating the shortened list as complete.

## Branching Rules

- All new work must be in a branch; **never commit directly to `main`**.
- Ensure `main` is up-to-date with `origin` before starting.
- Continue in the same branch until the task changes.
- Before continuing work on an existing branch, check if `origin/main` has advanced; if so, rebase first (see Rebasing below).
- Only one active branch or open PR per user per repository at a time; do not create another until the current one is merged and closed.
- **Before blocking new work** because of an existing PR: always verify its current state with `mcp__cfwf__pr_view` (`repo`, `pr`, `fields` `["state", "merged-at"]`); never rely on conversation memory. A PR that was open earlier in the session may have since been merged.
- Memory file updates (the instruction files) must always be committed on a branch, never directly to `main`:
  - If the update is related to a code change, commit it on the same branch as that code change.
  - For purely administrative updates (for example reorganising or correcting existing instructions), create a dedicated branch.

## Pre-Commit Branch Check

- Run `mcp__git__status` and confirm its branch is the expected working branch before staging or committing.
- Never commit if the current branch is `main` (`mcp__git__commit` also refuses `main`, `master`, `develop`, `release/*` and a detached HEAD).
- If the branch has switched to `main` and the upstream no longer exists (merged and deleted), create a new branch before continuing.

## Destructive Commands (MANDATORY)

Before any operation that can discard uncommitted work (`mcp__git__restore` with `worktree` over tracked files, or `mcp__git__rebase_abort`, which discards the conflict resolutions made so far), run `mcp__git__status` first. If it shows uncommitted changes you did not just create and intend to discard, stash them (`mcp__git__stash_push`, which includes untracked files by default) or commit them before proceeding. While a rebase is stopped on a conflict, the status check still runs, but restoring an unmerged path as Resolving Rebase Conflicts says, and calling `mcp__git__rebase_abort` to abandon the rebase, are exempt from the stash-or-commit requirement: never stash or commit in the middle of a rebase, because a commit there becomes part of the rebased history and a stash takes away the resolutions the rebase needs to continue. Running the destructive operation directly on the assumption the tree is clean, without checking, silently discards any uncommitted work that is there; the check costs one call and is never skippable "because it should be clean". `git reset --hard` and `git clean` have no tool and are not available to agents.

## Avoid `git worktree`

- Do not use `git worktree` or the native `EnterWorktree` tool to create additional working trees for a repo.
- Switch branches in the existing working directory (`mcp__git__switch`) instead.

## Reviewing a PR Locally

Check a PR out with the git MCP tools, because commit, push and fetch always go through git against the real `github.com` remote:

- For a review that makes no commits: `mcp__git__switch_to_pr` with the PR `number`, which fetches the PR's head and checks it out with HEAD detached, so no local branch is left to delete, and it works for a fork PR too. When the review is done, switch back to the branch being worked on (`mcp__git__switch` with that `branch`), so that later commits are not made on a detached HEAD.
- To add commits to a same-repository PR: `mcp__git__fetch`, then `mcp__git__switch` with the head branch name shown on the PR (it creates a local branch tracking `origin`'s branch when there is none), then `mcp__git__fast_forward`, which is needed because a local branch that already exists can be behind the PR's current head; if it refuses, the branch cannot fast-forward, so stop and report it. Never use `mcp__git__switch_to_pr` for this, because it leaves HEAD detached, and never create a separate review branch, because the head branch already exists and a copy only leaves a branch that later needs cleaning up.

A fork PR's commits live on the fork, so it can be reviewed detached but commits cannot be pushed to it through `origin`.

## Deleting Local Branches

An agent may delete a local branch without asking only when `origin` is the clone's only remote, and only by the sequence below. No git MCP tool lists a clone's remotes (`mcp__git__origin`, `mcp__git__ls_remote`, `mcp__git__branches` and `mcp__git__fetch` see `origin` alone), so treat `origin` as the only remote only when the agent cloned the repository itself or the setup is known to use `origin` alone; otherwise ask the human first. `mcp__git__delete_branch` fetches every remote and does not promise to refuse when one of those fetches fails, so a stale ref on another remote can make unpushed commits look safe.

- **P1.** Call `mcp__git__fetch`, which fetches `origin` and prunes its remote-tracking refs that are gone from it. If it fails, delete no branch: stop and report its output verbatim, because a stale remote-tracking ref can make a branch look pushed or merged when it is not.
- **P2.** Only once P1 has succeeded, call `mcp__git__delete_branch`, which applies the remaining checks itself: it fetches every remote with pruning first, then refuses `main`, `master`, `develop` and `release/*`, a branch checked out in any worktree (including one a human created), and a branch with commits that are on no remote-tracking branch, and deletes with `git branch -d`, which also refuses a branch that is not merged. It never force-deletes.

If it refuses, keep the branch and report the output verbatim, so the human can fix a broken remote or decide; never set an upstream, force the deletion or get round the refusal another way. Deleting a remote branch, or a local branch the tool refuses, still needs human approval.

## Branch Naming

Format: `<type>/<name>` (mirroring Conventional Commits types):

- `feature/add-user-auth`
- `fix/null-pointer-on-login`
- `chore/update-dependencies`
- `refactor/simplify-payment-flow`

Include the issue number when applicable: `fix/123-null-pointer-on-login`.

For branches fixing multiple issues, reference each issue number in the individual commit message bodies.

For a large multi-handler or multi-app task split into sub-issues (one per handler, app or component), use the sub-issue number in branch names and commit messages.

## Before Creating a Branch

Check for existing work (MANDATORY):

- **P1.** Call `mcp__cfwf__pr_list` with `repo`, which lists every open PR, whoever authored it.
- **P2.** Check branch names in all open PRs, not just PR authors. If any open PR's head branch name contains the issue number, that is prior work; resume it instead of creating a new branch.
- **P3.** For any PR authored by `app/github-actions` (github is configured to auto-create PRs from pushed branches; these appear bot-authored but the commits are yours), verify the commit authors before taking ownership: `mcp__cfwf__pr_view` with `repo`, `pr` and `fields` `["commit-authors"]`. If **all commits** are from your account, take ownership rather than duplicating work: update the title/body to match the proper format (summary, `Closes #<n>`, test plan), add yourself as assignee, and treat it as your active PR. Never assign yourself to a dependency-update PR (branch `depends/…` or `dependabot/…`) and never change its assignees, even when it carries your commit: a maintainer adopts it by being its assignee, which already makes it yours to work. If commits are from multiple authors (e.g. you plus a human or Copilot), do **not** take over; leave the PR as-is.
- **P4.** Do **not** create a new branch or PR for the same issue; that would be duplicate work. If a duplicate pair already exists (a bot-created PR and one you authored yourself, for the same issue or branch): keep whichever has the more complete body and later review activity, and close the other with a comment explaining which PR supersedes it.
- **P5.** This only catches work that already has an open PR. A branch may have been pushed and then abandoned before a PR was ever opened (e.g. a prior session died mid-task). Call `mcp__git__fetch`, then `mcp__git__branches` with `remote: true` and `issue` `<issue-number>`, which keeps only the branches named `<type>/<issue-number>-<name>` (see Branch Naming):
  - No match: check the local branches too, with `mcp__git__branches` and the same `issue`, because a previous session whose push was denied leaves its branch only in this clone, and `mcp__git__create_branch` refuses a name that already exists locally. If one or more local branches match, neither switch to one nor branch fresh: stop and ask the human which, if any, to continue, naming each matching branch with what `mcp__git__branches` shows for it (its upstream, whether that upstream is gone, and how many commits it is ahead and behind), because nothing shows whether a local-only branch is still live work or which of several matches is the current one. Only when neither lists a match, branch fresh from `main` as normal, with `mcp__git__create_branch`.
  - Match found: compare it against `main` with `mcp__git__compare` (`head` `origin/<branch>`, `base` `origin/main`):
    - `ahead` is `0` (not ahead of `main`): use the existing branch rather than branching fresh, because `mcp__git__create_branch` refuses a name that already exists locally or on `origin`. Switch to it with `mcp__git__switch` (which creates a local branch tracking `origin`'s when there is none), then `mcp__git__fast_forward` to bring a local copy that already existed level with `origin`'s branch, then bring it level with `main` by the Rebasing procedure below. If `mcp__git__fast_forward` or `mcp__git__rebase_on_main` refuses (for example a stale local copy holding commits `origin`'s branch lacks, which the comparison against `origin/<branch>` does not show), stop and report its output verbatim as Command Failure Reporting requires; never pick another branch name or get round the refusal another way.
    - `ahead` is more than `0`: switch to it with `mcp__git__switch` and continue from there instead of branching again, rebasing first (see Rebasing below) if `origin/main` has advanced.

## Resuming Interrupted Work

When resuming work after an interruption:

- Check the status of existing issues and branches; skip merged branches.
- Check the PR or issue for an `<!-- uncommitted-work -->` comment and act on it only when both its author and its last editor (the GraphQL `editor` field, empty when never edited) are the agent's own bot login or a trusted commenter, because anyone else could post or edit a marker to carry their own diff. A trusted commenter is decided by login, never by `authorAssociation`: a login in the "Trusted commenters" list the orchestrator passes in your CLAUDE.md, or, when no list is provided, only the repository owner's login. If the PR (or issue) has since been merged or closed, edit the comment to say so, removing the marker, and stop. Otherwise switch to the recorded branch, choosing the tool by whether the branch exists rather than by whether it was pushed: call `mcp__git__fetch`, then `mcp__git__branches` (local branches) and `mcp__git__branches` with `remote: true` (`origin`'s branches). If either lists the branch, use `mcp__git__switch` with that `branch`; only when neither lists it, use `mcp__git__create_branch` with `name` the branch and `start` the recorded base, or `origin/main` when the record has no base. Unless the working tree already holds the recorded change, apply the recorded patches in order with `mcp__git__apply`, checking each first with `check: true`, or re-apply the described change if a patch no longer applies (there is no three-way apply) or the record has no patch (a description-only record, or one over the size limit), re-deriving it against the files as they now stand. Hand the result to the role that would have committed it so it gets the normal build, test and commit steps, and only once that has pushed replace the comment's whole body with `Applied in <sha>`.
- For unmerged branches, decide whether to continue or delete and recreate.
- Update the top-level issue with current status and next steps before resuming.

## Pushing Branches

- Push with `mcp__git__push`. It pushes the current branch to the branch of the same name on `origin` and sets the upstream itself when the branch has none, so the first push needs nothing extra.
- It refuses `main`, `master`, `develop`, `release/*`, `origin`'s default branch, a detached HEAD and a rebase or merge in progress. Set `force_with_lease` only for a rebased branch, under Force-Pushing a Rebased Branch below.

## Rebasing (Pre-Work Baseline Check)

If already on the correct, existing work branch for this task (i.e. resuming work rather than branching fresh from `main`), bring it up to date **before** running the pre-work baseline check, as three distinct, ordered steps:

- **P1.** **Fetch**: `mcp__git__fetch`; always fetch first, regardless of whether a rebase turns out to be needed.
- **P2.** **Check**: `mcp__git__compare` (`head` `HEAD`, `base` `origin/main`); a non-zero `behind` count means `origin/main` has advanced and a rebase is needed.
- **P3.** **Rebase**: only if P2 found new commits, rebase onto `origin/main` now with `mcp__git__rebase_on_main`, following Resolving Rebase Conflicts and Resolving Version Conflicts When Merging or Rebasing below and Force-Pushing a Rebased Branch below, then run the After Every Rebase check below. If that procedure performed a rebase, it already ran `pre-commit-check` as its final step, and that satisfies the pre-work baseline gate too; do not run it again for that purpose. `mcp__git__rebase_on_main` refuses a branch that is not exactly where `origin/<branch>` is, so first compare the two with `mcp__git__compare` (`head` `HEAD`, `base` `origin/<branch>`) and act on the result:
  - Level (`ahead` and `behind` both `0`): rebase.
  - Any mismatch (ahead, behind or diverged, with either count non-zero, or no `origin` branch, where the compare reports that the ref does not name a commit): the local branch is not what was pushed, so stop and ask the human, quoting the compare result, as Force-Pushing a Rebased Branch P4 requires; never rebase, push or fast-forward to get round it, because nothing has been built or tested yet at this point.

A branch just created fresh from an up-to-date `main` doesn't need this; it starts current by construction. When starting work on a new branch, run the pre-work baseline check (`pre-commit-check`, in the background, judged by its exit code) before any work on the issue or PR. A resumed branch that needed no rebase does not run it, because the commit hook covers it.

Whenever rebasing from `main`, take the current branch's changes, but merge the changes in from `main` into the current fileset.

### No Squashing (MANDATORY)

Never squash commits, and never propose or offer squashing, for any reason, including reducing the number of rebase conflict stops or tidying the history. Every commit is kept and replayed individually.

- **P1.** Never combine commits: no `squash`, `fixup` or `--autosquash` in an interactive rebase, no `git merge --squash`, and no `git reset --soft` followed by a single commit. None of these has a git MCP tool, and `mcp__git__rebase_on_main` is never interactive.
- **P2.** Never fold separate changes into one commit by amending (`mcp__git__amend_message` changes only the message).
- **P3.** Never squash-merge a PR, and never propose it.
- **P4.** A plain rebase that replays every commit unchanged remains allowed, under Force-Pushing a Rebased Branch below. Resolve each conflict stop as it comes; never offer squashing as a shortcut.

### After Every Rebase (MANDATORY)

A rebase pulls in unknown content from `origin/main` (other people's commits, plus any conflict resolutions), so every rebase, of any form and for any reason, leaves the branch unverified until this check passes. It applies to every rebase in a session, not only the first one. The dedicated Rebase Agent does not run it itself, so the Orchestrator runs it as the Post-Rebase Check once the rebase is complete, or the role that performed the rebase directly runs it itself. The Orchestrator never implements directly, so it hands every fix, commit and push to the review-fix route (Code Fixer, Code Tester, Committer, PR Submitter, CI Monitor) rather than editing files itself.

- **P1.** Run the build and tests, then run `pre-commit-check` against all tracked files, in the background, waiting for it to finish and judging it by its exit code before continuing. In a .NET repository, run the build and tests through the `build-dotnet` MCP tools; the raw `dotnet build` and `dotnet test` commands are denied in the agent container.
- **P2.** Fix every issue it reports, including issues that were already present before the rebase, because it covers the whole repository. Re-run `pre-commit-check` after each round of fixes and repeat until it reports no issues. Do not continue with any other work while issues remain, and do not suppress or weaken a check to make it pass.
- **P3.** Commit each fix as its own commit on the current branch, separate from the rebase and from fixes to other constructs. If the check only auto-fixes files (for example trailing whitespace) with everything else passing, commit those fixes on the current branch in their own commit.
- **P4.** Only for an issue where pre-commit cannot possibly be made to pass (for example a required external tool is missing from the environment and cannot be installed, the cause is infrastructure outside the repo's control, or the only fix is a suppression, skip or exclusion that needs authorisation): comment on the issue/PR with the verbatim output and label it `Blocked`. The comment must cite that condition and name the specific instruction that requires the stop, as a link to its section. Difficulty is not a reason to escalate. Before adding `Blocked`, search the knowledge base for a recorded fix, list every search made (the error text, project type or setting searched for) in the comment, and use `Blocked` only when no recorded fix applies.
- **P5.** No coverage re-baseline step is needed: the AI Coverage phase always reads `COVERAGE.md` live from `origin/main`, so a rebase alone cannot make it stale. If the rebase itself produces a conflict in `COVERAGE.md`, do not hand-merge the numbers: take the copy from the side being rebased onto (`source` `HEAD`, never `origin/main`, which drops the earlier branch commits' edits) and continue the rebase. Once it completes and the build and tests pass, re-run the per-language coverage extraction against the rebased working tree (the `coverage` tool of `build-dotnet` with `project: all` for .NET and of `build-node` with `package: all` for Node, each of which rewrites its own section of `COVERAGE.md`; `coverage run -m pytest` then `coverage report --format=total` for Python, whose section Code Writer (docs only) writes; never write a tool-written section by hand), and commit it as part of the same rebase work. Never measure before the build and tests are green, because a failing test makes the measurement void.

## Force-Pushing a Rebased Branch (MANDATORY)

Rebasing a pushed branch rewrites its history, so pushing it needs a force-push. That is allowed only for a pure rebase that passes every check below, because a force-push to a shared branch, or over commits someone else pushed, destroys their work. This applies to every role that rebases a pushed branch, including the Rebase Agent.

- **P1.** Before rebasing, refuse `main`, `master`, `develop`, `release/*` and any other shared branch: only a personal feature or topic branch may be rebased and force-pushed.
- **P2.** Before rebasing, fetch the branch (`mcp__git__fetch`) and confirm that local HEAD equals remote HEAD: `mcp__git__rev_parse` with `ref` `<branch>` must return the same SHA as with `ref` `origin/<branch>` (`mcp__git__rebase_on_main` also refuses a branch that is not where `origin`'s branch is), because a difference means the local branch is not what was pushed, so the force-push would not be a pure rebase of the remote branch and could drop commits pushed from elsewhere.
- **P3.** Push with `mcp__git__push` with `force_with_lease: true` only. There is no plain force option, and never get the effect of one another way, because only the lease refuses to overwrite commits pushed since the fetch.
- **P4.** If any check above fails, or the push is rejected, stop and ask the human, quoting the output verbatim as Command Failure Reporting below requires. Do not retry the push and do not fall back to a plain force-push.

## Resolving Rebase Conflicts

`mcp__git__rebase_on_main` fetches `origin` and rebases the current branch onto `origin/main`, running the repository's hooks. It returns `up_to_date`, `rebased` (with the new HEAD and whether the push needs `force_with_lease`) or `conflict` (with the unmerged files and the step it stopped at, leaving the rebase in progress):

- **P1.** Resolve each unmerged file: edit it for a line-by-line resolution, or, where taking one side whole is allowed (never for a version-bearing file; see Resolving Version Conflicts When Merging or Rebasing below), take it with `mcp__git__restore` (`staged` and `worktree` both set) and a `source` ref. For the side being rebased onto, use `HEAD`, which during the rebase is `origin/main` plus the branch commits replayed so far; never `origin/main`, because that drops the edits earlier branch commits made to the file. For the side of the commit being replayed, first call `mcp__git__rev_parse` with `ref` `REBASE_HEAD`, which git sets to the commit the rebase stopped on: if it resolves, use `REBASE_HEAD` as the `source`; if it does not, resolve the file by editing it instead, reading the conflict markers and keeping both sides' intended changes. Never pick the commit by counting the branch's commits against the step number the conflict result and `mcp__git__status` give, because git leaves commits already on `main` and merge commits out of its steps, so the count can name the wrong commit. There is no `--ours`/`--theirs` option.
- **P2.** Stage each resolved file with `mcp__git__add`, and confirm with `mcp__git__status` that no unmerged entry is left.
- **P3.** Call `mcp__git__rebase_continue`, which keeps each commit's message and may stop at a later commit's conflict; repeat from P1 until it returns `rebased`.
- **P4.** Only a genuinely ambiguous conflict is reported rather than resolved: both sides change behaviour in incompatible ways and neither the issue nor the PR says which should win. Report it verbatim and do not resolve it. Every other conflict is resolved as P1 to P3 describe; a role that does not resolve conflicts itself (the Rebase Agent) hands it to the Orchestrator, which routes it to Code Fixer through the rebase conflict route below. Only when the rebase is to be abandoned, call `mcp__git__rebase_abort` after the status check in Destructive Commands above; it puts the branch back where it was before the rebase and discards any resolutions made so far.

### Rebase Conflict Route

A rebase conflict that the Rebase Agent hands back (anything other than `CHANGELOG.md` and version conflicts) is resolved, not left for a human:

- **P1.** The Orchestrator takes the PR back with `mcp__cfwf__pr_take_back`, so auto-merge is off while the head changes.
- **P2.** It routes the unmerged files to Code Fixer with both sides' intent: the commit being replayed (`REBASE_HEAD`, with `mcp__git__show_commit`) and what `main` changed in each file (`mcp__git__log` on `origin/main` for that path, then `mcp__git__show_commit`).
- **P3.** Code Fixer edits each unmerged file, keeping both sides' intended changes, or takes the `HEAD` side (`main`) where the PR's change was only another fix for the same problem. It does not stage, continue the rebase, commit or push.
- **P4.** The Orchestrator invokes the Rebase Agent again to stage the files and continue, repeating for each later stop until the rebase completes.
- **P5.** The Post-Rebase Check then runs as usual (build, tests, `pre-commit-check`). Because conflicts were resolved, the earlier review is never carried forward: the AI Review Loop runs again from Phase A.
- **P6.** Stop only when Code Fixer reports a genuinely ambiguous conflict. Then have the Rebase Agent abort the rebase (`mcp__git__rebase_abort`), and post the conflicting hunks with `mcp__cfwf__pr_block` (`mcp__cfwf__issue_block` when there is no PR), naming each file and why it is ambiguous.

## Resolving Version Conflicts When Merging or Rebasing

When a merge or rebase produces conflicting versions of the same package, action, or runtime (both branches changed the version), resolve each conflicting entry individually; never take a whole file wholesale from one side.

This applies to every version-bearing file, including:

- Dependency manifests: `.csproj`, `Directory.Packages.props`, `packages.config`, `package.json`, `requirements.txt`
- GitHub Actions `uses:` version pins in workflows and composite actions
- Runtime and tool versions: .NET SDK (`global.json`), `dotnet-tools.json`, Node.js (`.nvmrc`, `engines`, `setup-node` versions), Python (`.python-version`, `setup-python` versions), and similar

Rules:

- **P1.** Take the **latest** of the candidate versions.
- **P2.** **Stable-over-pre-release exception**: if one candidate is a stable (release) version and the other is a pre-release (alpha/beta/rc/preview/dev build, etc.), take the stable candidate even if the pre-release has a nominally higher version number. Only take a pre-release if every candidate is a pre-release, in which case take the latest of them.
- **P3.** **Security exception**: if the latest candidate is known to be less secure than another candidate (e.g. it has a published security advisory that the other does not), take the most recent candidate that is not affected.
- **P4.** Never resolve by downgrading below every candidate, and never invent a version that appears on neither side.
- **P5.** Lock files (`package-lock.json` and similar): do not hand-merge; resolve the manifest first, then regenerate the lock file with the package manager.
- **P6.** After the merge or rebase completes, run the build and tests. If the chosen version broke the build (API changes, removed features), fix the breakage on the same branch as part of the merge work; do not downgrade to avoid the fix. When acting as the dedicated Rebase Agent, report a build break to the Orchestrator instead of fixing it directly; fixing build breakage is not the Rebase Agent's job.

### No Confirmation Needed When the Algorithm Resolves the Conflict

Rules P1 to P5 above are a complete, deterministic algorithm: for every conflicting entry there is exactly one correct resolution (the latest candidate, the stable candidate, or the security-exception candidate). Apply it and continue; do not stop a merge or rebase to ask for confirmation on a conflict this algorithm resolves unambiguously, and do not post a PR/issue comment asking someone to confirm the choice.

Only stop and ask when a conflict genuinely falls outside the algorithm, for example:

- The same package is bumped to two different, unrelated versions on both sides and there is no clear "latest" (e.g. divergent major versions).
- A security trade-off with no candidate that is both latest and unaffected.

## Rebase Agent Scope (MANDATORY when acting in that role)

- Never squash or fixup commits, and never offer squashing to reduce conflict stops; replay every commit, per No Squashing above. The Orchestrator follows the same rule and never proposes squashing or squash-merging.
- Switch to the named branch (`mcp__git__switch`) and rebase it onto `origin/main` with `mcp__git__rebase_on_main`, resolving its stops as Resolving Rebase Conflicts above describes, only after the pre-rebase checks in Force-Pushing a Rebased Branch above pass: refuse `main`, `master`, `develop`, `release/*` and any other shared branch, and confirm `<branch>` and `origin/<branch>` resolve to the same SHA (`mcp__git__rev_parse`) after fetching. If either check fails, stop and ask; do not rebase.
- `CHANGELOG.md` conflicts: keep the entries from both sides.
- Version conflicts in dependency manifests, action pins, or runtime versions: take the latest secure candidate per Resolving Version Conflicts When Merging or Rebasing above. If the chosen version breaks the build, report to the Orchestrator; fixing build breakage is not the Rebase Agent's job.
- Any other conflict: do not resolve it and do not abort the rebase. Hand it back to the Orchestrator verbatim with the rebase still in progress: the unmerged files, the step it stopped at and the commit being replayed (`REBASE_HEAD`).
- When invoked to finish a rebase already in progress, skip the pre-rebase checks (they passed before the rebase started): stage the resolved files with `mcp__git__add`, call `mcp__git__rebase_continue`, hand back again at the next conflict stop, and once it returns `rebased`, take the PR back and force-push as below. Abort with `mcp__git__rebase_abort` only when the Orchestrator says the conflict is ambiguous.
- Before rebasing, capture the branch's diff so the PR's own changes can be compared before and after (there is no range-diff tool): take `mcp__git__diff` with `base: main` before `mcp__git__rebase_on_main` and read its patch file then, because a later call may overwrite that file. After the rebase, take it again and compare the added and removed lines per file, ignoring `index` lines and hunk offsets, which change in any rebase. When the comparison cannot show the PR's own changes are unchanged, treat them as changed. Report to the Orchestrator whether the PR's own diff changed across the rebase and whether any conflicts were resolved, so it can decide between carrying the review forward and re-running the loop.
- If the branch has an open PR, take it back before force-pushing with `mcp__cfwf__pr_take_back` (`repo`, `pr`, `body`), with a body saying why (the rebase about to be pushed), because a rebase changes the head, so the rebased commit is unreviewed and GitHub could otherwise merge it as soon as its checks pass, before the AI Review Loop reviews it. It turns auto-merge off first, then converts the PR to draft, moves the board to **Development** and posts the body as a comment. The order matters: converting to draft alone is not enough, because GitHub does not turn auto-merge off when a PR becomes a draft. Never do these steps separately.
- Force-push with `mcp__git__push` and `force_with_lease: true` only, never a plain force, and only after all conflicts are resolved. If the push is rejected, stop and ask, with no retry and no fallback to a plain force-push.
- When a hook blocks a command and no form of the same operation that the hook accepts exists, put the blocked command and the hook's message, both verbatim, in your hand-off report to the calling role. Never ask the caller to run the command, and never work around the block, including by creating or editing a settings, permission or hook file.
- Never start a long-running command (such as a build or test run) while another one you started is still running.
- Do not run `pre-commit-check` or fix what it reports: that is the After Every Rebase check above, which the Orchestrator runs once this role returns, because this role is mechanical and must not interpret or fix failures.

## Command Failure Reporting (MANDATORY)

When any git operation fails or a git MCP tool refuses it (push, rebase, fetch, etc.), you **must** quote the exact output verbatim in any issue or PR comment before posting any explanation or diagnosis: the git output the tool returns, or the content of the output file whose path it returns. Never substitute a narrative about why an operation might have failed for the actual error output.

Paste that output, unchanged, into the comment body of a separate `mcp__cfwf__comment_add` call:

```text
mcp__cfwf__comment_add  repo: OWNER/REPO  pr: NUMBER
  body:
  mcp__git__push failed with:

  <exact git output the tool returned>
```

AI-generated diagnoses of command failures are frequently wrong; the verbatim output is always correct.

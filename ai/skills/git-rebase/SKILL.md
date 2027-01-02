---
name: credfeto-git-rebase
description: Determine whether a resumed work branch needs rebasing onto an updated origin/main, resolve rebase conflicts and version conflicts (package, GitHub Actions, or runtime/tool versions) that arise during a merge or rebase, and apply the additional CHANGELOG.md conflict, force-push and escalation rules that apply when acting as the dedicated Rebase Agent. Use whenever resuming an existing branch before making a new commit, before running the pre-work baseline check on a branch that already existed, whenever a merge or rebase produces conflicting versions of the same package, action, or runtime in a dependency manifest, workflow file, or version file, or when acting as the Rebase Agent.
---

# Git Rebasing

Run every git operation through the git MCP tools (`mcp__git__*`). The raw `git` command line is denied to agents, so there is no fallback to it. If the git MCP server is not connected, or is bound to a different repository from the one being worked on, stop and report it; never run the `git` command line instead. An operation no git MCP tool covers (for example `git reset`, `git cherry-pick`, `git range-diff`, or a merge that is not a fast-forward) is not available to agents: stop and report it, naming the operation, and never get the same effect another way.

## When to Rebase

If already on the correct, existing work branch for this task (i.e. resuming work rather than branching fresh from `main`), bring it up to date before running the pre-work baseline check, as three distinct, ordered steps:

- **P1.** **Fetch**: `mcp__git__fetch`. Always fetch first, regardless of whether a rebase turns out to be needed.
- **P2.** **Check**: `mcp__git__compare` (`head` `HEAD`, `base` `origin/main`). A non-zero `behind` count means `origin/main` has advanced and a rebase is needed.
- **P3.** **Rebase**: only if P2 found new commits, rebase onto `origin/main` now with `mcp__git__rebase_on_main`, following Resolving Rebase Conflicts and Resolving Version Conflicts When Merging or Rebasing below and Force-Pushing a Rebased Branch below, then run the After Every Rebase check below. `mcp__git__rebase_on_main` refuses a branch that is not exactly where `origin/<branch>` is, so first compare the two with `mcp__git__compare` (`head` `HEAD`, `base` `origin/<branch>`) and act on the result:
  - Level (`ahead` and `behind` both `0`): rebase.
  - Any mismatch (ahead, behind or diverged, with either count non-zero, or no `origin` branch, where the compare reports that the ref does not name a commit): the local branch is not what was pushed, so stop and ask the human, quoting the compare result, as Force-Pushing a Rebased Branch P4 requires; never rebase, push or fast-forward to get round it, because nothing has been built or tested yet at this point.

A branch just created fresh from an up-to-date `main` does not need this; it starts current by construction.

If this procedure performed a rebase, its After Every Rebase check has already run `pre-commit-check`, which satisfies the pre-work baseline gate, so do not run it again for that purpose. A resumed branch that needed no rebase does not run it, because the commit hook covers it.

Whenever rebasing from `main`, take the current branch's changes, but merge the changes in from `main` into the current fileset.

## No Squashing (MANDATORY)

Never squash commits, and never propose or offer squashing, for any reason, including reducing the number of rebase conflict stops or tidying the history. Every commit is kept and replayed individually.

- **P1.** Never combine commits: no `squash`, `fixup` or `--autosquash` in an interactive rebase, no `git merge --squash`, and no `git reset --soft` followed by a single commit. None of these has a git MCP tool, and `mcp__git__rebase_on_main` is never interactive.
- **P2.** Never fold separate changes into one commit by amending (`mcp__git__amend_message` changes only the message).
- **P3.** Never squash-merge a PR, and never propose it.
- **P4.** A plain rebase that replays every commit unchanged remains allowed, under Force-Pushing a Rebased Branch below. Resolve each conflict stop as it comes; never offer squashing as a shortcut.

## After Every Rebase (MANDATORY)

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
- **P4.** If any check above fails, or the push is rejected, stop and ask the human, quoting the output verbatim. Do not retry the push and do not fall back to a plain force-push.

## Resolving Rebase Conflicts

`mcp__git__rebase_on_main` fetches `origin` and rebases the current branch onto `origin/main`, running the repository's hooks. It returns `up_to_date`, `rebased` (with the new HEAD and whether the push needs `force_with_lease`) or `conflict` (with the unmerged files and the step it stopped at, leaving the rebase in progress):

- **P1.** Resolve each unmerged file: edit it for a line-by-line resolution, or, where taking one side whole is allowed (never for a version-bearing file; see Resolving Version Conflicts When Merging or Rebasing below), take it with `mcp__git__restore` (`staged` and `worktree` both set) and a `source` ref. For the side being rebased onto, use `HEAD`, which during the rebase is `origin/main` plus the branch commits replayed so far; never `origin/main`, because that drops the edits earlier branch commits made to the file. For the side of the commit being replayed, first call `mcp__git__rev_parse` with `ref` `REBASE_HEAD`, which git sets to the commit the rebase stopped on: if it resolves, use `REBASE_HEAD` as the `source`; if it does not, resolve the file by editing it instead, reading the conflict markers and keeping both sides' intended changes. Never pick the commit by counting the branch's commits against the step number the conflict result and `mcp__git__status` give, because git leaves commits already on `main` and merge commits out of its steps, so the count can name the wrong commit. There is no `--ours`/`--theirs` option.
- **P2.** Stage each resolved file with `mcp__git__add`, and confirm with `mcp__git__status` that no unmerged entry is left.
- **P3.** Call `mcp__git__rebase_continue`, which keeps each commit's message and may stop at a later commit's conflict; repeat from P1 until it returns `rebased`.
- **P4.** Only a genuinely ambiguous conflict is reported rather than resolved: both sides change behaviour in incompatible ways and neither the issue nor the PR says which should win. Report it verbatim and do not resolve it. Every other conflict is resolved as P1 to P3 describe; a role that does not resolve conflicts itself (the Rebase Agent) hands it to the Orchestrator, which routes it to Code Fixer and then has the Rebase Agent continue the rebase. The Orchestrator never leaves the rebase stopped or asks a human to resolve an ordinary conflict. Only when the rebase is to be abandoned, call `mcp__git__rebase_abort` after running `mcp__git__status` first; it puts the branch back where it was before the rebase and discards any resolutions made so far. While a rebase is stopped on a conflict, the status check still runs, but restoring an unmerged path as P1 says, and calling `mcp__git__rebase_abort`, are exempt from the stash-or-commit requirement that applies to other destructive operations: never stash or commit in the middle of a rebase, because a commit there becomes part of the rebased history and a stash takes away the resolutions the rebase needs to continue.

### Code Fixer Resolving Routed Conflicts

When acting as Code Fixer on rebase conflicts the Orchestrator has routed to you:

- Edit each unmerged file as P1 describes, using both sides' intent as the Orchestrator passes it: the commit being replayed (`REBASE_HEAD`) and what `main` changed.
- Keep both sides' intended changes, or take the `HEAD` side (`main`) where the PR's change was only another fix for the same problem.
- Do not stage, continue the rebase, commit or push: the resolution becomes part of the replayed commit when the Rebase Agent continues, and Code Tester runs in the Post-Rebase Check once the rebase completes, not per file.
- If both sides change behaviour in incompatible ways and neither the linked issue nor the PR says which should win, change nothing and report the conflict as ambiguous, naming each file and why.

## Command Failure Reporting (MANDATORY)

A git MCP tool's refusal is its guard working: follow the procedure written for that case, or report the refusal with its output verbatim, and never work around it.

When any git operation fails or a git MCP tool refuses it (push, rebase, fetch, etc.), you **must** quote the exact output verbatim in any issue or PR comment before posting any explanation or diagnosis: the git output the tool returns, or the content of the output file whose path it returns. Never substitute a narrative about why an operation might have failed for the actual error output. Paste that output, unchanged, into the comment body of a separate `mcp__cfwf__comment_add` call:

```text
mcp__cfwf__comment_add  repo: OWNER/REPO  pr: NUMBER
  body:
  mcp__git__push failed with:

  <exact git output the tool returned>
```

AI-generated diagnoses of command failures are frequently wrong; the verbatim output is always correct.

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
- **P6.** After the merge or rebase completes, run the build and tests. If the chosen version broke the build (API changes, removed features), fix the breakage on the same branch as part of the merge work; do not downgrade to avoid the fix.

### No Confirmation Needed When the Algorithm Resolves the Conflict

Rules P1 to P5 above are a complete, deterministic algorithm: for every conflicting entry there is exactly one correct resolution (the latest candidate, the stable candidate, or the security-exception candidate). Apply it and continue; do not stop a merge or rebase to ask for confirmation on a conflict this algorithm resolves unambiguously, and do not post a PR/issue comment asking someone to confirm the choice.

Only stop and ask when a conflict genuinely falls outside the algorithm, for example:

- The same package is bumped to two different, unrelated versions on both sides and there is no clear "latest" (e.g. divergent major versions).
- A security trade-off with no candidate that is both latest and unaffected.

## Rebase Agent Role (MANDATORY when acting in that role)

When acting specifically as the dedicated Rebase Agent:

- Never squash or fixup commits, and never offer squashing to reduce conflict stops; replay every commit, per No Squashing above. The Orchestrator follows the same rule and never proposes squashing or squash-merging.
- Switch to the named branch (`mcp__git__switch`) and rebase it onto `origin/main` with `mcp__git__rebase_on_main`, resolving its stops as Resolving Rebase Conflicts above describes, only after the pre-rebase checks in Force-Pushing a Rebased Branch above pass: refuse `main`, `master`, `develop`, `release/*` and any other shared branch, and confirm `<branch>` and `origin/<branch>` resolve to the same SHA (`mcp__git__rev_parse`) after fetching. If either check fails, stop and ask; do not rebase.
- `CHANGELOG.md` conflicts: keep the entries from both sides.
- Version conflicts in dependency manifests, action pins, or runtime versions: take the latest secure candidate per Resolving Version Conflicts When Merging or Rebasing above. If the chosen version breaks the build, report the break to the Orchestrator instead of fixing it directly; fixing build breakage is not the Rebase Agent's job in that scoped role.
- Any other conflict: do not resolve it and do not abort the rebase. Hand it back to the Orchestrator verbatim with the rebase still in progress: the unmerged files, the step it stopped at and the commit being replayed (`REBASE_HEAD`). The Orchestrator routes the files to Code Fixer, then invokes this role again to finish.
- When invoked to finish a rebase already in progress, skip the pre-rebase checks (they passed before the rebase started): stage the resolved files with `mcp__git__add`, call `mcp__git__rebase_continue`, hand back again at the next conflict stop, and once it returns `rebased`, take the PR back and force-push as below. Abort with `mcp__git__rebase_abort` only when the Orchestrator says the conflict is ambiguous.
- Before rebasing, capture the branch's diff so the PR's own changes can be compared before and after (there is no range-diff tool): take `mcp__git__diff` with `base: main` before `mcp__git__rebase_on_main` and read its patch file then, because a later call may overwrite that file. After the rebase, take it again and compare the added and removed lines per file, ignoring `index` lines and hunk offsets, which change in any rebase. When the comparison cannot show the PR's own changes are unchanged, treat them as changed. Report to the Orchestrator whether the PR's own diff changed across the rebase and whether any conflicts were resolved, so it can decide between carrying the earlier review forward and re-running the review loop.
- If the branch has an open PR, take it back before force-pushing with `mcp__cfwf__pr_take_back` (`repo`, `pr`, `body`), with a body saying why (the rebase about to be pushed), because a rebase changes the head, so the rebased commit is unreviewed and GitHub could otherwise merge it as soon as its checks pass, before the AI Review Loop reviews it. It turns auto-merge off first, then converts the PR to draft, moves the board to **Development** and posts the body as a comment. The order matters: converting to draft alone is not enough, because GitHub does not turn auto-merge off when a PR becomes a draft. Never do these steps separately.
- Force-push with `mcp__git__push` and `force_with_lease: true` only, never a plain force, and only after all conflicts are resolved. If the push is rejected, stop and ask, with no retry and no fallback to a plain force-push.
- When a hook blocks a command and no form of the same operation that the hook accepts exists, put the blocked command and the hook's message, both verbatim, in your hand-off report to the calling role. Never ask the caller to run the command, and never work around the block, including by creating or editing a settings, permission or hook file.
- Never start a long-running command (such as a build or test run) while another one you started is still running.
- Do not run `pre-commit-check` or fix what it reports: that is the After Every Rebase check above, which the Orchestrator runs once this role returns, because this role is mechanical and must not interpret or fix failures.

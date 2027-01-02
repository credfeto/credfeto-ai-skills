---
name: credfeto-pre-work-healthcheck
description: Verify language/runtime prerequisites, run the pre-commit baseline against all tracked files, bootstrap COVERAGE.md when picking up a fresh issue, run the buildcheck check in .NET repositories, and re-check open branches/PRs for compliance whenever an instruction file changes, before starting any work on an issue or PR. Use at the start of every task, before writing any code, to ensure CI results are unambiguous.
---

# Pre-Work Health Check

Run these checks **before starting any work** on an issue or PR. Do not write code or make partial changes until every applicable check passes.

## 1. Language/Runtime Prerequisites (MANDATORY)

Verify all required languages and runtimes for the repository are installed. If any are missing, **stop**: do not scaffold code or make partial changes; ask the user to install them first.

If a required CLI tool is not found, **stop immediately and ask the user to install it**. Never:

- Search for the binary in alternative locations
- Manipulate `PATH` to try to find it
- Attempt to install it without being asked

## 2. Environment Health (MANDATORY)

If the environment is too broken to work in without first fixing infrastructure or tooling, **stop** and demand it be fixed. Do not work around broken tooling.

## 3. Pre-Commit Baseline Check (MANDATORY)

All new work must be in a branch; never commit directly to `main`. Ensure `main` is up-to-date with `origin` before starting.

Before staging or committing anything in these checks, run `mcp__git__status` and confirm its branch is the expected working branch. Never commit if the current branch is `main` (`mcp__git__commit` also refuses `main`, `master`, `develop`, `release/*` and a detached HEAD). If the branch has switched to `main` and the upstream no longer exists (merged and deleted), create a new branch before continuing.

Before any operation that can discard uncommitted work (`mcp__git__restore` with `worktree` over tracked files, or `mcp__git__rebase_abort`), run `mcp__git__status` first. If it shows uncommitted changes you did not just create and intend to discard, stash them (`mcp__git__stash_push`, which includes untracked files by default) or commit them before proceeding. While a rebase is stopped on a conflict, the status check still runs, but restoring an unmerged path while resolving it, and aborting the rebase, are exempt from the stash-or-commit requirement. The check is never skippable "because it should be clean".

If you are resuming an existing work branch (rather than branching fresh from an up-to-date `main`), bring it up to date **before** running the baseline check below, as three distinct, ordered steps. If this rebase procedure runs `pre-commit-check` (see step 3 below), that already satisfies the baseline check further down this section; do not run it a second time.

Run every git operation through the `git` MCP server's tools (`mcp__git__*`); the raw `git` command line is denied to agents in every directory, so there is no fallback to it. If the git MCP server is not connected in this session, or is bound to a different repository from the one being worked on, stop and report that; never run the `git` command line instead. An operation no git MCP tool covers (for example `git reset`, `git clean`, `git cherry-pick`, a merge that is not a fast-forward, `git worktree`, a `git config` write, fetching a remote other than `origin`, or deleting a remote branch) is not available to agents: stop and report it, naming the operation, and leave it to the human; never get the same effect another way. A tool's refusal is its guard working: follow the procedure written for that case, or report the refusal with its output verbatim, and never work around it.

1. **Fetch**: `mcp__git__fetch`, which always fetches every branch of `origin`; always fetch first, regardless of whether a rebase turns out to be needed.
2. **Check**: `mcp__git__compare` (`head` `HEAD`, `base` `origin/main`); a non-zero `behind` count means `origin/main` has advanced and a rebase is needed.
3. **Rebase**: only if step 2 found new commits, rebase onto `origin/main` now with `mcp__git__rebase_on_main`, which fetches `origin`, rebases the current branch onto `origin/main` and runs the repository's hooks, following the conflict and version-conflict rules below and the force-push rules below. It refuses a branch that is not exactly where `origin/<branch>` is, so first compare the two with `mcp__git__compare` (`head` `HEAD`, `base` `origin/<branch>`): level (`ahead` and `behind` both `0`) means rebase; any mismatch (ahead, behind or diverged, or no `origin` branch) means the local branch is not what was pushed, so stop and ask the human, quoting the compare result, and never rebase, push or fast-forward to get round it. Resolve any conflicting version bumps (package, action, or runtime versions) one entry at a time, never by taking a whole file wholesale from one side. This covers every version-bearing file: dependency manifests (`.csproj`, `Directory.Packages.props`, `packages.config`, `package.json`, `requirements.txt`), GitHub Actions `uses:` version pins in workflows and composite actions, and runtime and tool versions (.NET SDK in `global.json`, `dotnet-tools.json`, Node.js in `.nvmrc`, `engines` or `setup-node` versions, Python in `.python-version` or `setup-python` versions, and similar). Use these rules:
   1. Take the **latest** of the candidate versions.
   2. **Stable-over-pre-release exception**: if one candidate is a stable (release) version and the other is a pre-release (alpha/beta/rc/preview/dev build, etc.), take the stable candidate even if the pre-release has a nominally higher version number. Only take a pre-release if every candidate is a pre-release, in which case take the latest of them.
   3. **Security exception**: if the latest candidate is known to be less secure than another candidate (e.g. it has a published security advisory that the other does not), take the most recent candidate that is not affected.
   4. Never resolve by downgrading below every candidate, and never invent a version that appears on neither side.
   5. Lock files (`package-lock.json` and similar): do not hand-merge; resolve the manifest first, then regenerate the lock file with the package manager.

   These five rules are a deterministic algorithm: for every conflicting entry there is exactly one correct resolution. Apply it and continue; do not stop the rebase to ask for confirmation on a conflict this algorithm resolves unambiguously, and do not post a PR/issue comment asking someone to confirm the choice. Only stop and ask when a conflict genuinely falls outside it, for example the same package bumped to two unrelated versions with no clear "latest" (divergent major versions), or a security trade-off with no candidate that is both latest and unaffected.

   Never squash commits, and never propose or offer squashing, for any reason, including reducing the number of rebase conflict stops or tidying the history. Every commit is kept and replayed individually: no `squash`, `fixup` or `--autosquash` in an interactive rebase, no `git merge --squash`, no `git reset --soft` followed by a single commit (none of these has a git MCP tool, and `mcp__git__rebase_on_main` is never interactive), no amend to fold separate changes into one commit (`mcp__git__amend_message` changes only the message), and never squash-merge a PR. A plain rebase that replays every commit unchanged remains allowed; resolve each conflict stop as it comes.

   `mcp__git__rebase_on_main` returns `up_to_date`, `rebased` (with the new HEAD and whether the push needs `force_with_lease`) or `conflict` (with the unmerged files and the step it stopped at, leaving the rebase in progress). Resolve a conflict as follows:
   1. Resolve each unmerged file: edit it for a line-by-line resolution, or, where taking one side whole is allowed (never for a version-bearing file), take it with `mcp__git__restore` (`staged` and `worktree` both set) and a `source` ref. For the side being rebased onto, use `HEAD`, which during the rebase is `origin/main` plus the branch commits replayed so far; never `origin/main`, because that drops the edits earlier branch commits made to the file. For the side of the commit being replayed, first call `mcp__git__rev_parse` with `ref` `REBASE_HEAD`: if it resolves, use `REBASE_HEAD` as the `source`; if it does not, resolve the file by editing it instead, keeping both sides' intended changes. Never pick the commit by counting the branch's commits against the step number, because git leaves commits already on `main` and merge commits out of its steps. There is no `--ours`/`--theirs` option.
   2. Stage each resolved file with `mcp__git__add`, and confirm with `mcp__git__status` that no unmerged entry is left.
   3. Call `mcp__git__rebase_continue`, which keeps each commit's message and may stop at a later commit's conflict; repeat from step 1 until it returns `rebased`.
   4. Only a genuinely ambiguous conflict is reported rather than resolved: both sides change behaviour in incompatible ways and neither the issue nor the PR says which should win. Report it verbatim and do not resolve it. Every other conflict is resolved as steps 1 to 3 describe; a role that does not resolve conflicts itself (the Rebase Agent) hands it to the Orchestrator, which routes it to Code Fixer and then has the Rebase Agent continue the rebase. Only when the rebase is to be abandoned, call `mcp__git__rebase_abort` after running `mcp__git__status` (the stash-or-commit requirement for uncommitted changes does not apply while a rebase is stopped on a conflict: never stash or commit in the middle of a rebase); it puts the branch back where it was before the rebase and discards any resolutions made so far.

   When the branch has already been pushed, rebasing rewrites its history, so pushing it needs a force-push. That is allowed only for a pure rebase that passes every check below, because a force-push to a shared branch, or over commits someone else pushed, destroys their work. This applies to every role that rebases a pushed branch, including the Rebase Agent.
   - Before rebasing, refuse `main`, `master`, `develop`, `release/*` and any other shared branch: only a personal feature or topic branch may be rebased and force-pushed.
   - Before rebasing, fetch the branch (`mcp__git__fetch`) and confirm that local HEAD equals remote HEAD: `mcp__git__rev_parse` with `ref` `<branch>` must return the same SHA as with `ref` `origin/<branch>` (`mcp__git__rebase_on_main` also refuses a branch that is not where `origin`'s branch is), because a difference means the local branch is not what was pushed, so the force-push would not be a pure rebase of the remote branch and could drop commits pushed from elsewhere.
   - Push with `mcp__git__push` with `force_with_lease: true` only. There is no plain force option, and never get the effect of one another way, because only the lease refuses to overwrite commits pushed since the fetch.
   - If any check above fails, or the push is rejected, stop and ask the human, quoting the output verbatim. Do not retry the push and do not fall back to a plain force-push.

   Run the build and tests once the rebase completes. If the chosen version broke the build (API changes, removed features), fix the breakage on the same branch as part of the merge work; do not downgrade to avoid the fix. Then run `pre-commit-check` against all tracked files, in the background, and wait for its completion notification, judging it by its exit code before continuing (0 is a pass, anything else a failure; the waiting rules and the 30-minute deadline are set out under the baseline check below). Do this after every rebase in a session, not only the first. The Rebase Agent does not run this check itself: the Orchestrator runs it as the Post-Rebase Check once the rebase is complete, or the role that performed the rebase runs it directly. When the Orchestrator runs this check, it never edits files itself: it hands every fix, commit and push to the fix route (Code Fixer, Code Tester, Committer, PR Submitter, CI Monitor).
   - Fix every issue `pre-commit-check` reports, including issues that were already present before the rebase, because it covers the whole repository. Re-run it after each round of fixes and repeat until it reports no issues. Do not continue with any other work while issues remain, and do not suppress or weaken a check to make it pass.
   - Commit each fix as its own commit on the current branch, separate from the rebase and from fixes to other constructs, then continue.
   - Only for an issue that is genuinely fatal (pre-commit cannot possibly be made to pass, for example a required external tool is missing from the environment and cannot be installed, or the cause is infrastructure outside the repo's control, or the only fix is a suppression, skip or exclusion that needs authorisation): comment on the issue/PR with the verbatim output, citing that condition, and label it `Blocked`, and do not continue work. Difficulty is not a reason to escalate.
   - If it only auto-fixes files (e.g. trailing whitespace) with everything else passing: commit those fixes on the current branch in their own commit.

   No coverage re-baseline step is needed here: coverage is always measured against `origin/main`'s live `COVERAGE.md`, so a plain rebase cannot make it stale.

   **If the rebase itself produces a conflict in `COVERAGE.md`**: do not hand-merge the percentages; it is generated content, not hand-authored. Take the copy from the side being rebased onto: `mcp__git__restore` (`staged` and `worktree` both set) with `source` `HEAD`, which is `origin/main` plus the branch commits replayed so far (never `origin/main`, which drops their edits), then stage it with `mcp__git__add` and continue the rebase as the conflict steps above describe. Once it completes and the build/test step above passes, re-measure coverage (see step 4 below) against the rebased tree and commit the fresh `COVERAGE.md` as part of the same rebase work; do not leave `main`'s stale copy in place.

A branch just created fresh from an up-to-date `main` doesn't need this; it starts current by construction.

`mcp__git__fetch` always fetches every branch of `origin` and takes no ref, so it satisfies every step above that asks for a fetch of `main` or of a branch. It does not fetch other refs.

Run `pre-commit-check` only when starting work on a new branch (the baseline check below), after a rebase, or when explicitly asked to, whether in an interactive session or in an issue. There are no other times to run it: a commit (`mcp__git__commit`) runs the same hooks automatically, so running it separately before a commit only repeats work the commit does anyway. When a commit fails on a hook, fix the cause and retry the commit. The re-runs inside the rebase check are part of that check, not an extra trigger.

The Code Tester, Code Fixer and Code Writer roles are never a trigger: they never run `pre-commit-check` and never ask another role to run it. A hook failure on a commit goes back through the Committer. A role never runs two unbounded commands (build, test suite, `pre-commit-check`, commit) at the same time; it runs them one after another.

If you are starting a fresh branch from an up-to-date `main`, run the baseline check now, before starting any work on an issue or PR, to verify the repo is clean. Resuming an existing branch that needed no rebase does not run it, because the commit hook covers it:

```bash
pre-commit-check
```

**Always run this check in the background**: it is more likely than not to take a while to run, not an exception case to spot and handle specially. Backgrounding it does not mean walking away from it: you MUST then wait for it to finish and judge it by its exit code, in this same session, before doing anything else that depends on it. This is not optional. Wait for the harness's background-task completion notification and judge the check only by the exit code it reports (0 is a pass, anything else a failure); never use the `Monitor` tool, a poll loop or a match on text the command prints to decide that it has finished or passed. Time-box every background command to 30 minutes: the main session enforces the deadline, scheduling a wake-up (`ScheduleWakeup`) for 30 minutes later when it starts a long command or launches a role that will, reporting the overrun and stopping the command with `TaskStop` if it has not finished by then, and a sub-agent never enforces it itself. To report an overrun, tell the human in an interactive session which command is still running and for how long; in an unattended run, post the same as a comment on the work item, without the `Blocked` label. A sub-agent may end its turn while the check runs, but must never report or hand back before its completion notification arrives. The main session of an unattended run must **not** end its turn while the check runs, because a fresh, single-phase invocation that is never resumed starts with no memory of the wait, and the backgrounded check is killed when the run ends, so the result is never seen. If your own session genuinely is interactive and resumable, confirm that explicitly before treating "come back to this later" as safe; absent that confirmation, assume it is not.

When a role must wait for the backgrounded check without ending its turn (for example the main session of an unattended run), it waits with one blocking call instead of a poll loop: `cfwf-task-wait --output <file> --timeout 570`, where `<file>` is the output file named in the Bash command's `run_in_background` result, run in the foreground with the Bash tool's `timeout` set to 600000 and as its own Bash call, with nothing chained around it. Exit 0 means the command has finished, not that it passed: judge the check by its own exit code. Exit 4 means it is still running, so run the same call again. Never wrap `pre-commit-check` in a shell `timeout` command, because it is rejected outright. A long stretch with no new output is normal and is not a hang: never stop waiting for the completion notification, because only the main session stops a command, and only at the 30-minute deadline.

The same applies to `pre-commit`, `npm test`, `npm ci`, `npm install` and `bun test`, including when measuring coverage in step 4 below: always run each with `run_in_background`, never in the foreground and never wrapped in a shell `timeout` command, and never start one while another long-running command you started is still running.

1. If the check **auto-fixes** files (e.g. trailing whitespace, end-of-file) and everything else passes: commit those fixes in **their own commit** on the work branch before any new work, separate from the requested work, then proceed. If no work branch exists yet (for example a new issue still waiting for plan approval), discard the auto-fixes instead, only in files that had no uncommitted changes before the check ran (`mcp__git__restore` with those `paths` and `worktree: true`, after running `mcp__git__status` first, as the check regenerates them), and re-run the check once the work branch is created, because committing on `main` is forbidden. Do not open a separate branch or issue for them or add `Blocked`, because only one branch/PR is open per user per repository at a time, so a separate base-fix branch could never be opened alongside the work; the dedicated commit keeps the baseline fix distinguishable from the work in CI and review.
2. If the check **fails** with errors that require manual fixes: fix and commit them first, then proceed with the original work. Pre-commit and its component tools are improved incrementally precisely by encountering and fixing the problems they surface, so fixing a failure is part of the current work. Do not stop, escalate or add `Blocked` merely because the failure is unexpected, was not present originally, also fails on main, or requires changes outside the files you set out to edit (however many), including the pre-commit configuration or a component tool's own rules or config. The fix must be a genuine fix, not a suppression, skip or exclusion, unless separately authorised. If a component tool's fix is a package change (adding, changing, or removing a package reference), this does not automatically require the standard new-package approval-and-wait: follow the pre-commit/component-tool package-change conflict-resolution path instead, which still falls back to approval-and-wait if its own security review finds a genuine blocker.
3. If the check **still fails** after all fixing attempts and it is genuinely fatal (pre-commit cannot possibly be made to pass, for example a required external tool is missing from the environment and cannot be installed, or the cause is infrastructure outside the repo's control, or the only fix is a suppression, skip or exclusion that needs authorisation; otherwise keep fixing, as step 2 requires), cite that condition and:
   - For an issue: comment on the issue, label it `Blocked`, and do not start work.
   - For a PR: comment on the PR, label it `Blocked`, and do not continue work.

This ensures CI results are unambiguous; pre-existing failures are resolved before any new changes are introduced.

### Never block by deduction

Never block work based on inspecting config files and deducing that a tool might be missing. Always verify empirically: stage your changes with `mcp__git__add` and commit with `mcp__git__commit` as normal; the pre-commit hook runs automatically and aborts the commit cleanly if it fails, leaving your staged changes intact. Only block if that actually fails with a real error.

Inspecting `.pre-commit-config.yaml` and concluding a `language: system` tool is absent is not sufficient; the tool may be installed in a location not visible to `command -v` in the current shell context. This carve-out also covers a required CLI tool that appears missing under [Language/Runtime Prerequisites](#1-languageruntime-prerequisites-mandatory) above: do not conclude a pre-commit hook tool is absent just because `command -v` finds nothing in the current shell; verify by staging and committing as described here before blocking.

### Pre-Commit Hook Known Incompatibilities

- **dotenv-linter**: use `entry: dotenv-linter check`; v3.x requires the `check` subcommand before the filename.

## 4. COVERAGE.md Bootstrap for New Issues (MANDATORY)

Only when picking up a **new issue** by branching fresh from an up-to-date `main` (not resuming an existing branch): once the baseline hook in step 3 passes (or only auto-fixes, handled as above), check whether `COVERAGE.md` exists at the repo root. A missing `COVERAGE.md` means the coverage ratchet has never been applied to this repo, not that it can be skipped: if you are making changes, or have already made changes, to a repo without one, you **must** create it now and keep it maintained thereafter, regardless of whether the requested work touches code coverage at all. Do not treat this as a nice-to-have or defer it to a later PR; skipping it leaves the repo permanently ungated.

- **If it exists**, nothing further is needed: coverage is always compared against `origin/main`'s live copy later in the workflow, so there is no per-branch capture step and nothing to refresh here.
- **If it does not exist**, collect it now, while still on `main`, before creating the work branch:
  1. Measure the overall line-coverage percentage for each orchestrated language actually present in the repo:
     - **.NET**: run the `coverage` tool of the `build-dotnet` MCP server with `project: all` and take the per-assembly figures and the Overall (.NET) figure from its `job_result`. A successful run writes the .NET section of `COVERAGE.md` itself. The raw coverage commands are denied in the agent container, so if the `coverage` tool is not available, follow the `build-dotnet` MCP rules in section 5 (stop and report when the server is not connected; say so in your report when the server lists no such tool) instead of measuring another way. Skip .NET entirely if the repo has no `*.Tests` project. `UnitTests.props` **must** contain the `Microsoft.Testing.Extensions.CodeCoverage` package reference; if it is missing, stop and demand it is added. Do not install `coverlet.collector`, `coverlet.msbuild` or any VSTest data collector, and do not switch to `dotnet-coverage` or any wrapper tool.
     - **Node**: run the `coverage` tool of the `build-node` MCP server with `package: all`. It runs each package's `test:coverage` script and reads the Cobertura report the script writes (`coverage/cobertura-coverage.xml` by default), so the Vitest configuration must enable the `cobertura` reporter. A successful run writes the Node section of `COVERAGE.md` itself, and its `job_result` gives the per-package figures and the Overall (Node) figure. When the `build-node` server is not connected or does not list a `coverage` tool, measure as follows and report the figures; the Node section then keeps its committed figures, because only the tool writes it. If the repository's `package.json` defines a `test:coverage` script, that script takes precedence: run `npm ci` and then `npm run test:coverage` from the repository root with no arguments, `--prefix`, `cd` or redirects, and read `coverage/coverage-summary.json`. Otherwise Node coverage is pinned as Vitest with `@vitest/coverage-v8`, with the `json-summary` and `cobertura` reporters configured alongside whatever other reporters the repo already uses: run `npx vitest run --coverage`, then `jq '.total.lines.pct' coverage/coverage-summary.json`. Adding the Vitest packages to a repo's `package.json` for the first time still needs the normal human approval for third-party packages. Skip if the repo has no `package.json` with a configured test runner.
     - **Python**: pinned as `coverage.py` via `pytest`; run `coverage run -m pytest` then `coverage report --format=total` (prints only the overall percentage). Skip if the repo has no Python test suite.
     - **Shell**: always excluded; never attempt to measure it.

     Before reading any figure, confirm the test run exited 0 with every test passing: a measurement from a run with any failing test is void, so never read its coverage output, never write `COVERAGE.md` from it, and fix the failing test in the same PR before measuring again, whether or not it also fails on `main`. No instruction file, global or repo-local, may record a "known failure" or "pre-existing failure" exception that allows failing tests; if you find one, report it to the instruction file's owner rather than following it.
  2. Make sure `COVERAGE.md` at the repo root includes every one of the four languages as a section even when skipped (`n/a (no code)` for a language with no code/tests present; `excluded` for Shell, always, or for another language where every production assembly/package in it is deliberately marked to exclude it from coverage instrumentation because the repo itself is test-support/test-infrastructure; record a one-line rationale beneath `excluded` in that case). Never write or edit a section that a `coverage` tool writes (.NET, Node) by hand, with a shell command, or with an edit or write tool, because the tool owns the file's format. No `coverage` tool writes the Python section, the Mutation section or a `n/a (no code)` or `excluded` section, so Code Writer (docs only) writes those sections, and only those. Format (values illustrative):

     ```text
     # Coverage

     Generated by the AI Coverage phase. Do not edit by hand.

     ## .NET

     | Project | Line Coverage | Covered | Coverable |
     | --- | --- | --- | --- |
     | Credfeto.Bar | 74.0% | 370 | 500 |
     | Credfeto.Foo | 82.1% | 1234 | 1503 |
     | **Overall (.NET)** | **80.1%** | **1604** | **2003** |

     ## Node

     | Package | Line Coverage | Covered | Coverable |
     | --- | --- | --- | --- |
     | web-app | 91.4% | 457 | 500 |
     | **Overall (Node)** | **91.4%** | **457** | **500** |

     ## Python

     | Package | Line Coverage |
     | --- | --- |
     | **Overall (Python)** | 74.3% |

     ## Shell

     excluded

     ## Mutation

     | Language | Mutation Score | Killed | Survived |
     | --- | --- | --- | --- |
     | .NET | 61.5% | 640 | 400 |
     | Python | 0.0% | 0 | 12 |

     ---

     Captured at commit `<sha>` on <ISO-8601 date>.
     ```

     `<sha>` is the commit the numbers were measured against. Every successful `coverage` run rewrites the file, including a run made for any other purpose: undo that with `mcp__git__restore` (`paths` `["COVERAGE.md"]`, `worktree: true`) and never commit it, except as this step commits it. The file records only the coverage and mutation figures (the component rows, the Overall rows, any Mutation rows and the `<sha>` line); never record the command, tools, flags or runner used to measure them, and Code Writer (docs only) removes any such line found in the file.
  3. Create the work branch as normal and commit the resulting `COVERAGE.md` in **its own commit**, before starting the requested work. No separate branch or issue is needed for this bootstrap commit, as for the pre-commit auto-fix case above: only one branch/PR is allowed open per user per repository at a time, so there is no concurrent-bootstrap race to isolate against.
  4. `COVERAGE.md` will be overwritten again later in the same PR with the branch's live numbers once coverage is next measured; expect two commits touching the file over the branch's lifetime, that is not a conflict.

## 5. .NET Repository Health Check (MANDATORY when a `.csproj`, `.sln`, or `.slnx` file is present)

This is how the baseline check in step 3 runs in a .NET repository, so it runs when that check does (a fresh branch from `main`, or as the final step after a rebase), never when resuming an existing branch that needed no rebase.

1. Find the solution file (prefer `*.slnx` over `*.sln`; look in the repo root and `src/`).
2. Run the `buildcheck` tool of the `build-dotnet` MCP server.
3. If it fails:
   - Fix all reported issues. If a fix is a package change (adding, changing, or removing a package reference), this does not automatically require the standard new-package approval-and-wait: follow the pre-commit/component-tool package-change conflict-resolution path instead, which still falls back to approval-and-wait if its own security review finds a genuine blocker.
   - Verify with the `build` and `test` tools of the `build-dotnet` MCP server.
   - Commit the fixes with a conventional commit message and push.
   - Only proceed with the original work once buildcheck passes cleanly.
4. If buildcheck still fails after all fixing attempts:
   - For an issue: add a comment and label it `Blocked`; do not start work.
   - For a PR: comment on the PR and label it `Blocked`; do not continue work.

Run `FunFair.BuildCheck` only through the `buildcheck` tool of the `build-dotnet` MCP server, never as `dotnet buildcheck`, `dotnet tool run buildcheck` or a bare `buildcheck`, because the agent container denies those commands. Never search for a tool binary, add it to `PATH`, or invoke it directly as `~/.dotnet/tools/<toolname>`.

Use the `build-dotnet` MCP tools for every build, test, coverage, format and check run, because the raw commands they replace (`dotnet build`, `dotnet test`, `dotnet buildcheck` and so on) are denied in the agent container, so a raw run is refused, never a fallback. A session that has no build-dotnet tools because its role is not granted them (the Orchestrator) hands the build, test, coverage or check to the role that has them (Code Tester for tests and coverage), because the raw commands are denied there too. If no build-dotnet tools are available in a role that is granted them, the server failed to start or connect: stop the task, comment on the issue or PR that the build-dotnet MCP server is not connected, and add `Blocked`; never work around it with a raw command or a script that runs one. When the server is connected but does not list the tool for a task, the repository has nothing for that tool; say so in your report instead of composing a command. A job's `job_result` is the result: do not repeat a job to confirm it. An MCP job is a long-running command, so run only one at a time. Every tool except `detect`, `package_versions`, `job_status` and `job_result` starts a job and returns its id at once: wait for it by calling `job_result` with that id: it waits up to 240 seconds for the job to finish and then returns its outcome, sending progress while it waits. Call `job_result` again only while the `state` it returns is `running`. `job_status` is a single look at which step a job is on; never call it in a loop, and never put a shell wait or `sleep` around either call, because the server already does the waiting. Judge the job by `job_result`'s per-step exit codes, test counts and failing tests. A job is not a background shell command: do not wait for it with `cfwf-task-wait` or a completion notification. Before handing back, wait for every job you started to finish.

### NuGet Restore Dependency Errors (MANDATORY)

Restore errors `NU1603` and `NU1605` are dependency problems in the repository, not package-feed or infrastructure failures: fix them in your own PR and never add `Blocked` for them. Search the knowledge base for the error code before attempting the fix, and add or update the note once it is fixed.

Never modify `nuget.config`; it is managed by the repo owner, not by AI. Before searching for or adding a package, check which sources are configured with `dotnet nuget list source`, and use those sources rather than assuming nuget.org. Look up a package's available versions (MSBuild SDK packages in `global.json` included) with the `package_versions` tool of the `build-dotnet` MCP server, asking for pre-release versions only when the task explicitly needs one. Never fetch nuget.org URLs (`curl`, `WebFetch` or any HTTP call to `api.nuget.org`) and never pass `--source` pointing at nuget.org, because that skips the configured feeds.

- `NU1603` (a dependency's requested version is not found and another was resolved instead) and `NU1901` to `NU1904` (a package has a known vulnerability): update the dependency chain to its latest versions rather than pinning at the old one.
  - Find the direct `PackageReference` that pulls the chain in, because either package named may itself be transitive. Update that direct reference to its latest version first, then restore again.
  - Only if that does not clear the error or warning, add a direct `PackageReference` to the dependency. For `NU1603`, use its latest version, never below the resolved version. For `NU1901` to `NU1904`, use a patched version and add it only to the project that reports the warning.
  - Never add a `NuGetAuditSuppress` in place of these steps, because a suppression hides a vulnerability that an update fixes.
  - When the version chosen would be a pre-release and a stable release later in SemVer order exists, use the latest such stable release; otherwise use the latest version, pre-release included. Never move to a stable release below the version already referenced or, for a `NU1603` pin, below the resolved version.
  - Comment on the PR naming the missing package version (`NU1603`), or the vulnerable package version and its advisory (`NU1901` to `NU1904`), and the update made.
- `NU1605` (detected package downgrade): a direct reference is lower than the version a dependency now needs. Raise the direct reference to the newer version. A direct reference to a package that is also a transitive dependency is usually a security pin over a vulnerable transitive version: raise it, never remove it.
- After the fix, run the `restore` and `build` tools of the `build-dotnet` MCP server again and confirm the error or warning is gone and no new `NU1901` to `NU1904` warning appears.

All projects must be added to the solution file (`.slnx` or `.sln`), and all projects must pass `FunFair.BuildCheck` before committing: run the `buildcheck` tool of the `build-dotnet` MCP server.

If a build fails because `$(SolutionDir)` is undefined (e.g. imports guarded by `Exists('$(SolutionDir)...')` are silently skipped, leading to errors such as `NU5017`), fix it by ensuring the solution's `src/` directory has a `Directory.Build.props` that sets a fallback:

```xml
<Project>
    <PropertyGroup>
        <SolutionDir Condition="'$(SolutionDir)' == ''">$(MSBuildThisFileDirectory)</SolutionDir>
    </PropertyGroup>
</Project>
```

This makes `$(SolutionDir)` resolve correctly in solution-less build contexts (e.g. BenchmarkDotNet host processes, `dotnet watch`, direct project builds) without changing any project files.

## 6. Existing Work Check (MANDATORY)

Only one active branch or open PR per user per repository is allowed at a time; do not create another until the current one is merged and closed. **Before blocking new work** because of an existing PR, always verify its current state with `mcp__cfwf__pr_view` (`repo`, `pr`, `fields` `["state", "merged-at"]`); never rely on conversation memory, because a PR that was open earlier in the session may have since been merged.

Before branching:

1. Call `mcp__cfwf__pr_list` with `repo`, which lists every open PR, whoever authored it.
2. If any open PR's `headRefName` contains the issue number, that is prior work; resume it instead of creating a new branch.
3. For any PR authored by `app/github-actions` (github is configured to auto-create PRs from pushed branches; these appear bot-authored but the commits are yours), verify the commit authors before taking ownership: `mcp__cfwf__pr_view` with `repo`, `pr` and `fields` `["commit-authors"]`. If **all commits** are from your account, take ownership rather than duplicating work: update the title/body to match the proper format (summary, `Closes #<n>`, test plan), add yourself as assignee (never on a dependency-update PR, branch `depends/…` or `dependabot/…`, whose assignees you never change), and treat it as your active PR. If commits are from multiple authors (e.g. you plus a human or Copilot), do **not** take over; leave the PR as-is.
4. Do **not** create a new branch or PR for the same issue; that would be duplicate work. If a duplicate pair already exists (a bot-created PR and one you authored yourself, for the same issue or branch): keep whichever has the more complete body and later review activity, and close the other with a comment explaining which PR supersedes it.
5. This only catches work that already has an open PR. A branch may have been pushed and then abandoned before a PR was ever opened (e.g. a prior session died mid-task), so also check for a matching branch directly, using the `<type>/<issue-number>-<name>` naming convention. Call `mcp__git__fetch`, then `mcp__git__branches` with `remote: true` and `issue` `<issue-number>`, which keeps only the branches named `<type>/<issue-number>-<name>`:

   - No match: check the local branches too, with `mcp__git__branches` and the same `issue`, because a previous session whose push was denied leaves its branch only in this clone, and `mcp__git__create_branch` refuses a name that already exists locally. If one or more local branches match, neither switch to one nor branch fresh: stop and ask the human which, if any, to continue, naming each matching branch with what `mcp__git__branches` shows for it (its upstream, whether that upstream is gone, and how many commits it is ahead and behind). Only when neither lists a match, branch fresh from `main` as normal, with `mcp__git__create_branch`.
   - Match found: compare it against `main` with `mcp__git__compare` (`head` `origin/<branch>`, `base` `origin/main`):
     - `ahead` is `0` (not ahead of `main`): use the existing branch rather than branching fresh, because `mcp__git__create_branch` refuses a name that already exists locally or on `origin`. Switch to it with `mcp__git__switch` (which creates a local branch tracking `origin`'s when there is none), then `mcp__git__fast_forward` to bring a local copy that already existed level with `origin`'s branch, then bring it level with `main` by the rebase procedure in section 3 above. If `mcp__git__fast_forward` or `mcp__git__rebase_on_main` refuses, stop and report its output verbatim; never pick another branch name or get round the refusal another way.
     - `ahead` is more than `0`: switch to it with `mcp__git__switch` and continue from there instead of branching again, rebasing first (see the rebase procedure in section 3 above) if `origin/main` has advanced.

## 7. Rules Compliance for In-Flight Work (MANDATORY)

Whenever an instruction file is added or updated, re-evaluate all open branches and PRs against the new rules before continuing other work. Fix any non-compliance found; treat it the same as a CI failure.

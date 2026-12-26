---
name: credfeto-long-running-commands
description: Run long or unbounded-duration commands (npm test, npm ci, npm install, bun test, pre-commit/pre-commit-check, git MCP calls that run hooks such as a commit, and build-dotnet MCP jobs) safely, in the background where they are shell commands and never under a shell timeout wrapper, wait for the harness's completion notification and judge only by its exit code, enforce the 30-minute deadline, distinguish a denied (never-started) command from a killed or in-flight one, and diagnose sandbox-caused false timeouts in benchmark or performance tests. Use whenever about to run one of these commands, whenever tempted to use a Monitor tool or poll loop to wait for a background task, whenever a tool call is denied by a pre-execution policy hook or the permission system, or whenever a benchmark/performance test run fails with a timeout-shaped error.
---

# Running Long or Unbounded Commands Safely

## A Hook Denial Is Not a Killed or In-Flight Run (MANDATORY)

Everything about waiting below covers a command that was **accepted** and is now running. A command rejected outright by a pre-execution policy hook (for example, for missing a required backgrounding parameter) is a different case entirely: it **never started**. There is nothing in flight, and no later notification will ever arrive for it.

- Fix the specific thing the denial names and retry immediately, in the same turn.
- Never end a turn saying you are "waiting for it to finish" or "waiting for a completion notification" for a denied command; that command never ran, so nothing will ever complete. This matters most acutely in a single-shot session: there is no later turn for a notification to land in, so uncommitted work is silently abandoned, but the same misread is just as wrong in an interactive session with turns to spare.

## Read the Denial's Stated Reason Literally (MANDATORY)

- A denial of a raw `git` command means run that operation through its git MCP tool, not a general git problem; an operation no git MCP tool covers is not available to agents.
- A denial saying a command such as `npm test` must run with `run_in_background: true` means add that tool parameter, not switch to a different approach.
- Fixing one hook's violation at a time and retrying can trigger a second hook's denial on the same call, so satisfy every applicable rule in the one call that is retried rather than discovering them one by one. The most common case is a long-running command that must satisfy both a must-be-backgrounded hook and the wrapper-command blocklist at once: `pre-commit-check` invoked with `run_in_background: true` set on that same tool call and no `timeout` wrapper.
- Different denials on similar-looking commands usually come from **different** hooks with **different** fixes; do not average them into one general theory (e.g. "backgrounding is broken"). Read the exact hook name and message each time. For example, a plain `npm test` without `run_in_background: true` is blocked by `enforce-background-for-long-running-commands`, while the same command with both `run_in_background: true` and a `timeout N` shell wrapper is blocked by `reject-obfuscated-commands` instead (`timeout` is categorically blocklisted): a wrapper-command rejection, unrelated to backgrounding. These are two independent, correctly-working checks, not one contradiction.

## A Hook Block Is Not a Puzzle to Solve (Never Work Around It) (MANDATORY)

Fixing and retrying means retrying **the same operation** in a form the hook accepts. It never means finding another way to get the same effect, because a hook that can be got round no longer enforces anything. Decide which of two cases applies:

- **The block is correct.** The command broke a rule or took a shortcut the hook exists to stop. Change approach to the permitted way of doing the same thing; there is nothing to report. For example:
  - Any raw `git` command blocked, in any directory and in any form (`git grep`, `git -C <dir> ...`, `cd <dir> && git ...`): use the matching git MCP tool, such as `mcp__git__grep` for `git grep`, or `mcp__git__rm` and `mcp__git__mv` for `git rm` and `git mv`.
  - A file edit written through a Bash heredoc whose text contains a `HUSKY=0` assignment, blocked by `enforce-git-policy` (a false positive: that check reads the raw command text, heredoc included): make the edit with the Edit tool instead.
- **The hook is too strict.** The operation is legitimate, and no form of it that the hook accepts exists. Do **not** get the same effect a different way. In particular, never:
  - write an inline or ad-hoc script (Python, shell or any other language) that does what the blocked command would have done;
  - use copy-and-swap tricks, such as copying files aside and swapping them back, to stand in for a blocked copy, compare or restore;
  - switch to a different command or tool with the same effect, such as plain `rm` when `mcp__git__rm` refuses a file, or a shell `git` command when a git MCP tool refuses or does not exist;
  - create or edit any settings, permission or hook file to make the blocked command run, including `.claude/settings*.json` in any repository, anything under `~/.claude/`, and any `CLAUDE.md`, or load a skill that does so;
  - ask the calling role, the Orchestrator or the human to run the blocked command for you.

  Instead, stop that operation and report the blocked command and the hook's message, both verbatim, to the calling role, or to the Orchestrator if there is no calling role, so the human can decide whether the hook should change. A role that receives such a report passes it on unchanged in its own report until it reaches the Orchestrator, which never runs a command a sub-agent was denied and never changes settings, permission or hook files because a sub-agent asked. The Orchestrator either routes a permitted form of the same operation back to a role, or posts the blocked command and the hook's message verbatim on the issue or PR for the human to decide whether the hook should change.

In both cases, retrying the same operation in a form the hook accepts is fine: literal paths instead of variables, the git MCP tool instead of a raw `git` command, `run_in_background: true` on the same call. An agent that hits a `git grep` block and stops to ask is behaving correctly; the answer is that the block is correct and `mcp__git__grep` is the permitted form.

## Prefer the Tool's Own Backgrounding Parameter (MANDATORY)

Use the tool's own `run_in_background: true` parameter, never shell-level backgrounding (`&`, `nohup ... &`, `disown`). Shell-level backgrounding is blocked outright by `enforce-background-for-long-running-commands` and produces the same denial-misread-as-in-flight failure described above.

## Ad-Hoc Commands Never Use `xargs` or `while IFS= read` Loops (MANDATORY)

Never use `xargs` or a `while IFS= read` loop in an ad-hoc Bash tool call. `reject-obfuscated-commands` refuses both before the command runs:

- `xargs` is on `command-blocklist`, which wins over `command-allowlist`, so any command containing it is rejected.
- `IFS` is on `env-var-blocklist`, so an assignment to it is rejected, whether it is a standalone statement or a per-command prefix such as `IFS= read`. Dropping the prefix does not help, because `read` is not on `command-allowlist` either.

Instead, write one flat command per call: name the paths directly, or pass the whole list in one call (for example `shellcheck a.sh b.sh`), or use a tool that takes the whole list (for example `mcp__cfwf__pr_view` with `fields` `["state", "labels"]`).

Committed scripts and workflow steps do not pass through these hooks, so a fixed per-file command there may still use `xargs -0r`.

## A Permission Denial Is Not a Hook Denial (MANDATORY)

Claude Code has a second way to refuse a command: the permission system itself, sitting above the hook chain. Under `permissions.defaultMode: "dontAsk"`, a command that would normally prompt for approval is auto-denied instead. This is not a `PreToolUse` hook running; no hook name appears anywhere in the message.

Tell the two apart by the message shape, not by guessing at a cause:

- A **hook** denial names the hook and gives a reason, in one of two forms:
  - **Outright**: `Blocked outright (command did not run - stop and report this message verbatim, do not wait for it; do not reach the same outcome by another tool, language, container or file rewrite): <reason>`. Stop and report it; never route around it.
  - **Fix and retry**: `Blocked (command did not run - fix and retry only in the exact form this message names, do not wait for it): <reason>`. Retry only in the form the message names.
- A **permission** denial names no hook, states no rule, and gives no fix, typically just `Permission to use Bash has been denied because Claude Code is running in don't ask mode.` Read literally, it means that one command was refused, not Bash as a whole.

Both share one thing: the command **never ran**, so do not wait for it to finish.

- The most common cause of a permission denial is a search command that omits its mandated exclusions for secret-bearing files (`.env`, `.database`, `.claude`). A Bash command naming a directory (`find <dir>`, `grep -r ... <dir>`, `cd <dir> && ...`) is modelled as a read of everything under it; without the exclusions it cannot be proven that a secret-bearing path will not be read, so the call escalates, and under `dontAsk` an escalation comes back as a denial rather than a prompt. A `find` over a work tree containing a `.claude` directory, run without the mandated exclusions, is denied this way, while the same command scoped to a subtree with no secret-bearing file runs.
- One command can get a hook denial when run in the foreground (named hook, stated fix) and a permission denial when run in the background (naming neither). These are two different denial shapes, not one broken session. This differs from averaging two hook denials into one theory: one denial is a hook and the other is not.
- Identify which part of the command is being modelled as a broad read, narrow or exclude it, and retry, as the next section requires.

### A `dontAsk` Denial Refuses One Command, Not Bash (MANDATORY)

A `dontAsk` permission denial refuses only the one command it names. The message says "Permission to use Bash", but its scope is that single call: the command text did not match an allow rule, so it escalated, and under `dontAsk` the escalation came back as a denial. Bash stays available, and the next call is judged on its own text.

Never stop the session, report that "Bash is disabled", or treat the task as blocked because of a permission denial. It does not meet the environment-health stop bar, because nothing in the environment changed; only that command's shape was refused. Instead:

- **P1.** Rewrite the command in its rule-compliant form and retry it at once, in the same turn. Each of these shapes escalates for the same reason as a search without its exclusions: the permission system cannot prove what the call will touch from its text alone.
  - A git operation through its git MCP tool, never a shell `git` command in any form.
  - Literal values, not `$VAR` or any other shell expansion, because an allow rule matches the text as written and cannot see what a variable expands to.
  - One simple command per call, not a `;` or `&&` chain, because every part of a chain must match an allow rule on its own and one unmatched part denies the whole call; make separate tool calls instead.
  - The mandated exclusions for secret-bearing files on every search.
- **P2.** Only if the rule-compliant form is also denied, log it as the next section describes, then carry on with the rest of the task.

### Logging an Allowlist Request (MANDATORY)

A rule-compliant command that the permission system still denies needs a new allow rule, which only the owner can add. Record it where the owner collects these requests, so the need is not lost when the session ends:

- **P1.** Find the tracking issue in `credfeto/credfeto-orchestrator` by its title, `hook(reject-obfuscated-commands): Track requests to extend the command-allowlist`, with `mcp__cfwf__issue_search` with `repo` `credfeto/credfeto-orchestrator`, `text` `Track requests to extend the command-allowlist` and `state` `open`, never by a remembered issue number. Then check whether its comments already list the same command, or an allow rule that would cover it, reading them with `mcp__cfwf__issue_view` with `repo` `credfeto/credfeto-orchestrator`, `issue` set to the number found by title and `comments`. If either read fails, go straight to P2; a duplicate request is harmless.
- **P2.** Otherwise, comment on that issue (`mcp__cfwf__comment_add` with `repo` `credfeto/credfeto-orchestrator`, `issue` set to the number found by title, and `body`) with the exact denied command, why the task needs it, and the repository the session is working in. Put real line breaks in the body, never escaped `\n` sequences, because GitHub renders those as literal backslash-n characters, and use ASCII markers such as `[ ]`, `[~]` and `[x]` instead of emoji.
- **P3.** Continue with the rest of the task. The request is for the owner to act on later; it does not block the current work.

## Run Each Command Plainly (MANDATORY)

This applies to every tool (`npm`, `dotnet`, `bun`, `pip`, `git` and so on), not to one in particular.

- Run each command as one plain command from the working directory.
- Never add a `cd`, a `;` or `&&` chain, a redirect to a file (such as `> $TMPDIR/out.log`), or a pipe (such as `| tail`): each of those forms makes the permission allow list reject the call, while the plain form is allowed.
- Read the output from the tool result instead of redirecting or piping it.
- A tool-specific directory option (such as `npm --prefix <dir>`) is allowed only where that tool's own instructions say so, and only for a directory inside the allowed roots.

## Background Tasks and Monitor Tool (MANDATORY)

A long command runs with `run_in_background: true`. The role then waits for the harness's background-task completion notification and judges pass or fail only by the exit code that notification reports. It never uses the `Monitor` tool or a poll loop to wait for a command, because a poll condition that can never be met loops for ever and blocks the session, and the only reliable signal that a command has finished is the harness's own notification.

### Finishing Background Work Before Handing Back

- **P1.** A role waits for the completion notification of each background command it started (a build, a test run, `pre-commit-check`) and judges the command only by the exit code the notification reports: 0 is a pass and anything else is a failure. A git MCP call that runs hooks is not a background command: it blocks until git finishes, has no completion notification, and is judged by the result it returns (for `mcp__git__commit` and `mcp__git__amend_message`, `committed`, or `timedOut` with `elapsedSeconds` and an output file). It never matches text the command prints, either to decide that the command has finished or that it succeeded, and never polls the command's output file for any text, including the harness's own `[exited with code N]` line, because test runners and hooks print whatever they like (`bats` prints TAP, for example), and waiting for a string the command never prints never ends. Reading the output once the notification has arrived, to find the cause of a failure, is fine.
- **P1a.** When a role must wait for a background Bash command without ending its turn (for example the main session of an unattended run, as P2 describes), it waits with one blocking call instead of a poll loop: `cfwf-task-wait --output <file> --timeout 570`, where `<file>` is the output file named in the Bash command's `run_in_background` result, run in the foreground with the Bash tool's `timeout` set to 600000 and as its own Bash call, with nothing chained around it. Exit 0 means the command has finished and the end of its output is printed, not that the command passed: judge the command itself by its own exit code as P1 describes; exit 4 means it is still running, so run the same call again. `cfwf-task-wait` is only for background Bash commands: a sub-agent's result arrives on its own when it finishes, so it needs no wait, and `cfwf-task-wait` refuses a sub-agent's output file.
- **P2.** A sub-agent may end its turn while a background command it started is still running, because the harness holds the sub-agent and wakes it once when the command finishes, with the command's exit code. It never reports or hands back while the command is still running, because its report would describe a result it has not seen. The main session of an unattended `-p` run must not end its turn while such a command is running, because ending its turn ends the run and can leave the command killed before it finishes, leaving the half-done state P3 describes.
- **P3.** A role never stops a background command it started with `TaskStop`, except for the deadline use in P4, because the command must finish and clean up after itself, and killing it can leave a stale `.git/index.lock`, partial build output or a push in an unknown state. Nothing in the harness bounds how long a command runs, so the 30-minute deadline is enforced by the main session instead, as the rules for waiting below describe.
- **P4.** `TaskStop` has only these uses:
  - the main session stopping a background shell command that has overrun the 30-minute deadline (an in-flight git MCP call cannot be stopped this way);
  - the Orchestrator stopping a sub-agent that has already delivered its final report and is only repeating it.

## Never Truncate These Commands (MANDATORY)

This governs the timeout on the command actually doing the work (a call rejected outright for missing `run_in_background: true` never ran).

`pre-commit`/`pre-commit-check`, `npm test`, `npm ci`, `npm install`, and `bun test` have no bounded, predictable duration: `pre-commit` (and `pre-commit-check`, a wrapper that runs it against the existing checked-out repo) can run a heavy hook chain (`dotnet buildcheck` across every project, a .NET build through a large analyzer stack, `trivy`, `hadolint`), and test runs scale with what changed. There is no timeout value that is both practical and safe to pick for any of these commands, so do not try to pick one. A commit runs the same hooks through `mcp__git__commit`, which is a single call that returns only once they finish, so it needs no backgrounding. The call takes no timeout parameter, and the server's own commit timeout can be as long as 3 hours, so the 30-minute deadline still applies: the main session's wake-up covers the role making the call, and at 30 minutes the main session reports the overrun as the rules for waiting below describe and decides what happens next. A result with `timedOut` true means git was stopped and nothing was committed: report it with its `elapsedSeconds` and output file, never retry it blindly, and let the main session decide what happens next.

- **Run only one of these commands at a time**; see One Long-Running Command at a Time below.
- **Always run these commands via `run_in_background`; never in the foreground, regardless of how fast the specific run is expected to be.** This is unconditional, not a per-invocation judgement call.
- **Never wrap any of these in a shell `timeout` command as a substitute or a belt-and-braces addition** (e.g. `timeout 590 npm test ...`), whether or not `run_in_background: true` is also set. `timeout` is on the categorical blocklist of the `reject-obfuscated-commands` hook and is rejected outright, independently of the backgrounding rule: plain `run_in_background: true` on the unwrapped command is already unbounded and needs no additional wrapper. A missing `run_in_background` and a banned `timeout` wrapper are denied by different hooks and are unrelated; read which hook actually fired rather than assuming a single general conflict.
- Wait for the harness's completion notification and judge the command only by the exit code it reports, subject to the same 30-minute deadline. Backgrounding these commands is not exempt from that deadline; it replaces a short, unsafe foreground cutoff with one deadline that the main session enforces.
- **A long stretch with no new output is normal and is not a hang.** Do not interpret silence as a failure and manually cancel or kill the command on that basis. Never stop waiting for the completion notification; only the main session stops a command, and only at the 30-minute deadline.
- A foreground command that reaches the tool's timeout is moved to the background, not killed. Wait for its completion notification as for any other background command.
- A killed run does not just fail; it skips the target process's own cleanup (a bash `EXIT` trap, .NET's `IDisposable` teardown, etc.), leaving orphaned temp directories, lock files, or half-applied state behind. Orphaned temp directories under a shared path can break other tools that walk the same path.
- In a .NET repository, build and test through the build-dotnet MCP tools; the raw `dotnet build` and `dotnet test` commands are denied in the agent container. An MCP job is not a shell command: it is not started with `run_in_background` and not waited for with `cfwf-task-wait`; wait for it with `job_result`, never by polling `job_status`.
- Other `dotnet` commands that stay available (`dotnet pack`, `dotnet publish`, `dotnet changelog` when it runs as the changelog MCP tools' fallback, etc.) are not covered by this section; they may run in the foreground, but **always with an explicit maximum timeout set on the tool call**, never the tool's built-in default (e.g. Claude Code's Bash tool defaults to 2 minutes when no `timeout` is given; use the maximum available, e.g. 600000ms/10 minutes, explicitly). If even that maximum is not enough, use `run_in_background` and wait for the completion notification instead of accepting a truncated run.

### One Long-Running Command at a Time (MANDATORY)

- **P1.** A role never starts a long-running command while another long-running command it started is still running: it waits for the first command's completion notification before starting the next. "Long-running" means every command named in the Never Truncate These Commands section above (`pre-commit`/`pre-commit-check`, `npm test`, `npm ci`, `npm install`, `bun test`) plus any other build, test or lint run started with `run_in_background` (for example `bats test/`), plus every job started through a build-dotnet MCP tool, which a role waits for with `job_result`, plus every git MCP call that runs the repository's hooks (`mcp__git__commit`, `mcp__git__amend_message`, `mcp__git__push`, `mcp__git__rebase_on_main`, `mcp__git__rebase_continue`), which returns only once they finish. The CI Monitor role's `mcp__cfwf__pr_checks_wait` call is not a long-running command for this rule, because it only reads check status from GitHub and uses almost no memory. This is because each of these commands can use most of a small host's memory, and two at once can get the whole session OOM-killed, losing every in-flight task.
- **P2.** The rule applies across the whole session, not only within one role: the Orchestrator never has two roles running long-running commands at the same time, and never starts its own long-running command while a role it launched is running one.
- **P3.** A role that must run several checks (for example `pre-commit-check` and then `bats test/`) runs them one after another, never in parallel, each waiting for the previous one's completion notification.
- **P4.** Running two unbounded commands (build, test suite, `pre-commit-check`, commit) at the same time is never allowed; run them one after another.

## Rules for Waiting (MANDATORY)

- **P1.** **Prefer foreground for quick, bounded commands** (a single `grep`, `ls`, and similar; git always goes through the git MCP tools, and a commit through `mcp__git__commit`, which is never backgrounded). **Always background project build/test/hook tooling instead** (`pre-commit`/`pre-commit-check`, `npm test`, `npm ci`, `npm install`, `bun test`), regardless of how fast a specific run is expected to be, and run only one at a time. Use `run_in_background: true` for any other command that genuinely takes many minutes (e.g. a full integration-test run) and you have independent work to do while waiting.
- **P2.** **Time-box every background command to 30 minutes.** Nothing in the harness bounds how long a command runs, so the main session enforces the deadline: when it starts a long command itself, or launches a role that will, it schedules a wake-up (`ScheduleWakeup`) for 30 minutes later. `ScheduleWakeup` is not available inside sub-agents, so a sub-agent never enforces the deadline itself. If the command, or the role, has not finished when the wake-up fires, the main session reports the overrun:

  - In an interactive session, tell the human which command is still running and for how long.
  - In an unattended run, post the same as a comment on the work item, without the `Blocked` label, because the work is still in progress rather than waiting on a human:

    ```text
    mcp__cfwf__comment_add  repo: <owner/repo>  issue: <number>
      body: Still running after 30 minutes: <what>; stopping it at the deadline.
    ```

    Use `pr` `<number>` instead of `issue` if the work item is a PR. For a git MCP call, end the body with `; waiting for the call to return.` instead, because it is not stopped.

  Then the main session stops an overrunning background shell command with `TaskStop`, never the role that started it. The role wakes with the command's non-zero exit code and reports that the command was stopped at the deadline, so the failure is handled like any other. An in-flight git MCP call cannot be stopped with `TaskStop`, so the role making it is not stopped mid-call: the overrun is reported when the wake-up fires (or, when the main session made the call itself, as soon as the call returns, because it cannot act on its wake-up before then), and the call's own result, `timedOut` or otherwise, is judged when it returns.

  The CI Monitor role's `mcp__cfwf__pr_checks_wait` call needs no such wake-up and is never stopped, because it ends at its own `timeoutMinutes` limit and only reads.

## Sandbox-Caused False Timeouts in Benchmark/Perf Tests (MANDATORY)

If a build or test run (a build-dotnet MCP job, or a raw test command in another language) that includes a benchmark or performance-test project fails with a timeout-shaped error (e.g. "configured timeout ... reached", "command took longer than the timeout", "Failed to set up high priority (Permission denied)"), do not conclude this is a genuine pre-existing or environmental limitation in the codebase before ruling out your own execution sandbox as the cause:

- **P1.** Re-run the identical command with sandboxing disabled if your tool supports it (e.g. a `dangerouslyDisableSandbox`-style flag); a build-dotnet MCP job runs in the server's own process, so for one, go straight to P4.
- **P2.** Reproducing the same failure on a clean `main`/base branch does **not** rule out the sandbox; if you're still running inside the same sandboxed shell, that reproduction is confounded and proves nothing about the codebase itself.
- **P3.** If the failure disappears or measurably improves with sandboxing disabled, the sandbox was throttling CPU/resources; report this plainly; do not describe the benchmark suite as broken or flaky.
- **P4.** If still uncertain after disabling sandboxing, say so explicitly and ask the user to run the identical command in their own terminal before asserting any diagnosis; never present a sandbox artefact as a confirmed pre-existing bug.

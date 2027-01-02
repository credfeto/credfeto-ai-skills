---
name: credfeto-code-review
description: Completes a code review of the pending changes on the current branch or a pull request, reading them only through the git MCP tools (mcp__git__status, mcp__git__compare, mcp__git__diff against the default branch's merge base and against HEAD, mcp__git__log, and the untracked files) and, for a pull request, the cfwf MCP tools (mcp__cfwf__pr_view, mcp__cfwf__pr_diff, mcp__cfwf__pr_comments), finding correctness, reuse, simplification and efficiency issues newly added by the change, using one parallel sub-agent per category, posting each finding inline with mcp__cfwf__pr_review_comment and reporting the findings. Use whenever a code review of the pending changes is needed where raw git is denied.
---

# Code Review

Review only what this change adds or alters, for correctness, reuse, simplification and efficiency. Security and compliance are not part of this review; they belong to the security review.

Read the change set only through the git MCP tools and, for a pull request, the `cfwf` MCP tools. Never use raw `git` or `gh`, because raw git is denied in agent sessions. A git or `cfwf` MCP tool that is listed by name only is available, not missing: before the first call, load the schemas of all the ones you expect to use, by their exact names, in a single tool-search call. Never call one with empty or guessed arguments to discover its parameters.

## Gather the Change Set

- GIT STATUS: call `mcp__git__status`. Its untracked entries are new files that no diff includes; when it lists more than 200 entries, `Read` the file whose path it returns for the full list. An untracked entry ending in `/` is a new folder: list the files under it with `mcp__git__ls_files`, with `path` set to the folder and `untracked: true`, which leaves out the files git ignores; when its result has `truncated` true, `Read` the full list from the file named by `fullListFile`. Never list it with `Glob`, because `mcp__git__ls_files` leaves out the files git ignores and `Glob` does not. Never read an untracked binary file or one too large to read in full; name it in `skipped` as unreviewed.
  - Never read, print or quote an untracked secret-bearing file (see SECRET-BEARING FILES below), even when `.gitignore` does not cover it. Name it in `skipped` as unreviewed and as a possible secret about to be committed.
- DEFAULT BRANCH: call `mcp__git__compare` with `base: origin/HEAD`. `origin/HEAD` follows the remote's default branch, whatever its name, so never assume `main`, and never use `base: main` or `not_in_main` in any call, because both always mean `main`. If that call fails because `origin/HEAD` does not resolve, call `mcp__git__compare` with `base: origin/main` instead. The ref whose call succeeded is BASE; keep its `ahead` count and its `mergeBase` sha, and report BASE in `base`, so a reader can tell when the `origin/main` fallback applied. If neither ref resolves, or `mergeBase` is null because the branch shares no history with BASE, the review did not run, and `skipped` says which of the two it was.
- FILES MODIFIED AND DIFF CONTENT: call `mcp__git__diff` with `base: ref` and `ref` set to BASE, and `Read` the patch file whose path it returns, all of it, before the next call. Then call `mcp__git__diff` with `base: head` and `Read` its patch file, all of it. The first shows the committed changes since the merge base of `HEAD` and BASE; the second shows the uncommitted changes, staged and unstaged. Then `Read` each untracked file from GIT STATUS in full. A diff result with `diffBytes` 0 and no `diffFile` path means there are no changes of that kind, and an empty untracked file reads as empty; neither is a failed read.
  - Before you read a patch file, check its diff's file summary for a secret-bearing file. If it lists one, never read that patch file: call `mcp__git__diff` again with the same `base` (and `ref`) and `paths` set to every other file it listed, at most 50 paths per call, splitting them across as many calls as needed and reading each patch file in full before the next call. Name the secret-bearing file in `skipped` as unreviewed and as a possible committed secret, quoting none of its contents. If the summary is truncated (`truncated` true), it may hide a secret-bearing file, so never read that patch file: read the files it lists through the same `paths` calls and name the review as partial in `skipped`.
- COMMITS: when `ahead` is above 0, call `mcp__git__log` with `count` set to `ahead` (at most 100). The list is context only: it is exact only for a branch with no merges from the default branch, so never treat a commit as part of the change from this list alone. When `ahead` is above 100, say in `skipped` that the commit list shows only the newest 100.
- PULL REQUEST: when you are given a pull request, also call `mcp__cfwf__pr_view` with `repo` and `pr` for its title and description, `mcp__cfwf__pr_diff` with `repo` and `pr` for the diff GitHub holds, and `mcp__cfwf__pr_comments` with `repo` and `pr` for its earlier comments and review threads.

SECRET-BEARING FILES: a file named `.env`, `.env.*`, `*.env` or `.database`, any file under a `.claude/` folder, or any file the repository's local AI instructions mark as secret-bearing, holds credentials or private configuration. Never search, read, print or quote one, in this review or in any sub-task it starts: give every `Glob` and `Grep` a pattern that cannot match one, or filter its results before reading any file, and never `Read` one. Where such a file is part of the change, name it in `skipped` as unreviewed.

## What to Review

Review the complete diff you read. Report only issues the change itself adds or alters; list a bug you notice in code the change does not touch in `preExistingBugs` instead.

- **Correctness**: logic errors, boundary conditions, wrong conditionals, unhandled edge cases, and behaviour that does not match the intent described in the issue or PR. Flag only logic that provably does not match the intent of the change, never style or structure. Prioritise errors that could cause incorrect results, data corruption or silent failures.
- **Reuse**: new code that duplicates an existing utility, library function, shared component or extension point the repository already has. Flag it only when the existing code clearly covers the same need without modification, because reuse that needs it modified is a refactor. Prioritise reuse that removes duplication across multiple call sites.
- **Simplification**: needless complexity (overly nested logic, or methods too long to reason about), duplication, leaky abstractions or methods doing more than one thing, and redundant or unnecessary mutable state. Flag only clear violations, not stylistic preferences, and never formatting or naming style, which linting tooling enforces. Prioritise issues that harm maintainability or introduce technical debt.
- **Efficiency**: poor algorithms or data structures, redundant work, and unnecessary memory use, where the cost is measurable rather than theoretical. Never flag a micro-optimisation or a cold path that is not performance-critical. Prioritise hot paths, loops and data access patterns.

A candidate that conflicts with a rule the build-time static analyser stack enforces (Roslynator, SonarAnalyzer, Meziantou, Threading, Security Code Scan and others) or `FunFair.CodeAnalysis` enforces is dropped: the static analyser's rule always wins, and the analyser-compliant code stays as it is.

## Method

Launch one sub-agent per category (Correctness, Reuse, Simplification, Efficiency), all in parallel. Give each everything above that applies to its category. Each reports `{"clean": true}` or `{"clean": false, "findings": [{"file": "...", "line": ..., "issue": "...", "suggestion": "..."}]}`. Skip false positives.

## Post the Findings

When you were given a pull request, post each finding once. Put real line breaks in `body`, never escaped `\n` sequences, and use ASCII markers rather than emoji:

- Inline, with `mcp__cfwf__pr_review_comment` with `repo`, `pr`, `path`, `line` and `body`. It reads the PR's head commit itself, so never pass a commit SHA. Check `mcp__cfwf__pr_comments` before posting again.
- When the tool refuses because the line is not part of the diff, post the finding as a PR comment with `mcp__cfwf__comment_add` with `repo`, `pr` and `body` instead.

## Report

If the review did not run to the end (a git or `cfwf` MCP call failed, a patch file, list file or untracked file it should read could not be read, or a sub-agent returned missing or malformed output), say that the review did not run and name the step that failed. Never treat a review that did not run as "no findings".

Report:

- The findings, as `{"clean": true}` or `{"clean": false, "findings": [...]}`, with each finding in the shape the sub-agents use.
- `base`: the BASE ref used.
- `preExistingBugs`: each bug noticed outside the change, with its file, line and description.
- `skipped`: each file not reviewed and why.

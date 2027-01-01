---
name: credfeto-code-review
description: Completes a code review of the pending changes on the current branch or a pull request, reading them only through the git MCP tools (mcp__git__status, mcp__git__compare, mcp__git__diff against the default branch's merge base and against HEAD, mcp__git__log, and the untracked files) and, for a pull request, the cfwf MCP tools (mcp__cfwf__pr_view, mcp__cfwf__pr_diff, mcp__cfwf__pr_comments), finding correctness, reuse, simplification and efficiency issues newly added by the change, filtering false positives in parallel sub-tasks, posting each finding inline with mcp__cfwf__pr_review_comment and replying with a JSON findings report. Use whenever a code review of the pending changes is needed where raw git is denied.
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
- PULL REQUEST: when you are given a pull request, also call `mcp__cfwf__pr_view` with `repo` and `pr` for its title and description, `mcp__cfwf__pr_diff` with `repo` and `pr` for the diff GitHub holds, and `mcp__cfwf__pr_comments` with `repo` and `pr` for its earlier comments and review threads. Never raise a finding again that the PR's comments already carry.

SECRET-BEARING FILES: a file named `.env`, `.env.*`, `*.env` or `.database`, any file under a `.claude/` folder, or any file the repository's local AI instructions mark as secret-bearing, holds credentials or private configuration. Never search, read, print or quote one, in this review or in any sub-task it starts: give every `Glob` and `Grep` a pattern that cannot match one, or filter its results before reading any file, and never `Read` one. Where such a file is part of the change, name it in `skipped` as unreviewed.

## What to Review

Review the complete diff you read, and read the code on both sides of each changed line for context. Report only issues the change itself adds or alters; list a bug you notice in code the change does not touch in `preExistingBugs` instead.

- **Correctness**: logic errors, boundary conditions, wrong conditionals, unhandled edge cases, and behaviour that does not match the intent stated in the PR or the surrounding code.
- **Reuse**: new code that duplicates an existing utility, library function, shared component or extension point the repository already has.
- **Simplification**: needless complexity, duplication, or mutable state that a simpler construct would remove.
- **Efficiency**: poor algorithms or data structures, redundant work, and unnecessary memory use, where the cost is measurable rather than theoretical.

A candidate that conflicts with a rule the build-time static analyser stack enforces (Roslynator, SonarAnalyzer, Meziantou, Threading, Security Code Scan and others) or `FunFair.CodeAnalysis` enforces is dropped: the static analyser's rule always wins, and the analyser-compliant code stays as it is.

## Method

1. Use one sub-task to find candidates. Give it everything above, and have it return each candidate with its file, line, severity (`high`, `medium` or `low`), category (`correctness`, `reuse`, `simplification` or `efficiency`) and a message saying what is wrong and how to fix it.
2. For each candidate, start its own sub-task to filter out false positives, running them as parallel sub-tasks. Each filter reads the code, never runs a command and never writes a file, checks that the issue is real, is added by this change, is not already raised in the PR's comments and does not conflict with a static analyser rule, and scores its confidence from 1 to 10.
3. Keep only the candidates the filter scored 8 or above. These are the findings.

## Post the Findings

When you were given a pull request, post each finding once:

- Inline, with `mcp__cfwf__pr_review_comment` with `repo`, `pr`, `path`, `line` and `body`. It reads the PR's head commit itself, so never pass a commit SHA. Check `mcp__cfwf__pr_comments` before posting again.
- When a finding cannot be anchored (the tool refuses because the line is not part of the diff, or the finding has no single line), post it as a top-level PR comment with `mcp__cfwf__comment_add` with `repo`, `pr` and `body` instead.

## Report

If the review did not run to the end (a git or `cfwf` MCP call failed, a patch file, list file or untracked file it should read could not be read, or a sub-task returned missing or malformed output), its `status` is `did-not-run` and the report names the step that failed. Never treat a review that did not run as "no findings".

Your final reply must be this JSON object and nothing else:

```json
{
  "status": "findings",
  "base": "origin/HEAD",
  "findings": [
    {
      "file": "src/Example.cs",
      "line": 42,
      "severity": "high",
      "category": "correctness",
      "message": "The loop stops one item early because it uses < Count - 1; use < Count."
    }
  ],
  "preExistingBugs": [],
  "skipped": []
}
```

- `status`: `clean` when there are no findings, `findings` when there is at least one, or `did-not-run`.
- `base`: the BASE ref used, or null when neither ref resolved.
- `findings`: every finding kept in step 3, each with `file`, `line`, `severity`, `category` and `message`.
- `preExistingBugs`: each bug noticed outside the change, with its file, line and a message.
- `skipped`: each file not reviewed and why, and, for a review that did not run, the step that failed.

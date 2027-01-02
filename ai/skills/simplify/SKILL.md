---
name: credfeto-simplify
description: Simplifies the pending changes on the current branch, reading them only through the git MCP tools (mcp__git__status, mcp__git__compare, mcp__git__diff against the default branch's merge base or a given ref and against HEAD, and the untracked files), running parallel reuse, quality, efficiency and altitude reviewers that each return JSON edit proposals, then applying the surviving edits itself without committing, pushing or asking. Use in place of the built-in /simplify wherever a simplify pass is needed, including the AI Review Loop's simplify phase run by the Code Fixer, where raw git is denied.
---

# Simplify

Simplify only what the change adds or alters, and apply the edits directly. This replaces the built-in `/simplify` outright, with no fallback to it: raw git is denied in agent sessions, and whether the built-in `/simplify` runs shell git is unconfirmed, so it is not run to find out, because it edits the working tree.

Read the change set only through the git MCP tools. Never use raw `git`. A git MCP tool that is listed by name only is available, not missing: before the first call, load the schemas of all the ones you expect to use, by their exact names, in a single tool-search call. Never call one with empty or guessed arguments to discover its parameters.

Run unattended: never ask a question, never commit and never push. Hand the edits back to the caller.

## Gather the Change Set

- GIT STATUS: call `mcp__git__status`. Its untracked entries are new files that no diff includes. An untracked entry ending in `/` is a new folder: list the files under it with `mcp__git__ls_files`, with `path` set to the folder and `untracked: true`.
- BASE: when the caller gives a ref, BASE is that ref; `mcp__git__diff` takes a single ref, not a range. Otherwise call `mcp__git__compare` with `base: origin/HEAD`, and if `origin/HEAD` does not resolve, with `base: origin/main`; the ref whose call succeeded is BASE. Never use `base: main`, because the default branch is not always `main`. If neither ref resolves, the pass did not run; say so.
- DIFF: call `mcp__git__diff` with `base: ref` and `ref` set to BASE, and `Read` the patch file it returns, all of it; this covers the changes from the merge base of BASE and `HEAD` to `HEAD`. When BASE came from the default branch, also call `mcp__git__diff` with `base: head` for the uncommitted changes and `Read` its patch file in full, then `Read` each untracked file in full. When the caller gave the ref, the uncommitted changes are not part of the scope.
- Read a file's current contents with `Read`, or another revision with `mcp__git__show_file`.

SECRET-BEARING FILES: a file named `.env`, `.env.*`, `*.env` or `.database`, any file under a `.claude/` folder, or any file the repository's local AI instructions mark as secret-bearing, is never searched, read, printed, quoted or edited, in this pass or in any sub-agent it starts. When a diff's file summary lists one, never read that patch file: diff again with `paths` set to every other file it listed. Name the secret-bearing file in the report as skipped.

## Principles

1. Preserve behaviour: a change that alters what the code does, its output, side effects or error handling, is never applied.
2. Clarity over brevity: a shorter form that is harder to read is never applied.
3. Respect house conventions: the repository's instruction files and `CLAUDE.md` win over a reviewer's preference.

A candidate that conflicts with a rule the build-time static analyser stack enforces (Roslynator, SonarAnalyzer, Meziantou, Threading, Security Code Scan and others) or `FunFair.CodeAnalysis` enforces is dropped: the analyser's rule wins.

## Reviewers

Launch one reviewer per lens, all in parallel, as sub-agents (`Agent` with `subagent_type: general-purpose` and `model: sonnet`). Give each the diff, the principles, the secret-bearing file rule and its lens. Reviewers never edit files. Each returns only JSON:

```json
{"findings": [{"file": "...", "old_string": "...", "new_string": "...", "rationale": "...", "confidence": "high|medium|low"}]}
```

`old_string` is copied exactly from the file's current contents and is unique in it.

- **Reuse**: new functions that duplicate existing helpers; inline logic that should use an existing utility (string manipulation, path handling, environment checks, type guards); similar patterns in utility folders, shared modules and adjacent files.
- **Quality**: redundant state; parameter sprawl; copy-paste with slight variation; leaky abstractions; stringly-typed code; verbose patterns such as `== true` or a redundant `else` after `return`; unnecessary JSX nesting; conditionals nested three or more levels deep; comments that say what the code does, keeping only a non-obvious why.
- **Efficiency**: unnecessary work, including N+1 patterns; missed concurrency; hot-path bloat; recurring no-op updates that need a change-detection guard, and updater callbacks that must return the same reference when nothing changed; time-of-check to time-of-use races; unbounded structures, missing cleanup and listener leaks; overly broad operations. No premature optimisation.
- **Altitude**: code written at the wrong level of abstraction for where it sits: low-level detail inlined into high-level flow that belongs in a named helper, a helper or layer that adds nothing over what it wraps, and logic placed in a layer that does not own it.

## Apply

1. Collect every reviewer's findings. Count a reviewer whose output is missing or is not valid JSON as a parse failure.
2. Group the findings by `file` and `old_string`, and keep one per group; when they differ, prefer Quality, then Reuse, then Efficiency, then Altitude. When two findings conflict, keep the one the principles favour; when the principles cannot decide, apply neither.
3. Sort the findings by file, then by position in the file.
4. Where two findings overlap in the same file, apply only the first.
5. Apply the findings top to bottom with `Edit`, re-reading each file first. Skip a finding whose `old_string` is no longer in the file, without asking. On an `Edit` error, stop editing that file and carry on with the next.

## Report

- Per file, each edit applied.
- "Noticed but not applied": each finding dropped, and why.
- `Totals: applied N, deduped M, principle-rejected K, stale-anchor skips L, parse failures P`.
- `base`: the BASE used, and each file skipped and why.

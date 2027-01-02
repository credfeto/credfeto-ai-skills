# Simplify

[Back to Local Instructions Index](index.md)

These rules define the `credfeto-simplify` skill and the simplify pass that uses it. They take precedence over the global instructions wherever those name the built-in `/simplify`.

## Use in Place of the Built-in `/simplify`

- Wherever the AI Review Loop's simplify phase, the Code Fixer role, the Pattern Sweep or any other instruction says to run `/simplify`, run the `credfeto-simplify` skill instead. It replaces the built-in `/simplify` outright, with no fallback to it.
- The reason is that raw git is denied in agent sessions: `credfeto-simplify` reads the change set only through the git MCP tools. Whether the built-in `/simplify` runs shell git is unconfirmed; no evidence either way has been recorded, and it is not run to find out, because it edits the working tree.
- The Code Fixer runs it, because it edits files. It never commits, pushes or asks a question; the pass runs unattended and hands its edits back to the caller.

## Scope

- Simplify only what the change adds or alters, never the whole tree.
- Read the change set only through the git MCP tools: `mcp__git__status` for untracked files (listing a new folder with `mcp__git__ls_files` with `untracked: true`), then `mcp__git__diff`, reading each patch file it returns in full. Never use raw `git`. A git MCP tool listed by name only is available, not missing: load the schemas of all the ones expected to be used in a single tool-search call before the first call.
- By default, find the base with `mcp__git__compare` with `base: origin/HEAD`, falling back to `base: origin/main` when `origin/HEAD` does not resolve, because the skill is installed globally and the default branch is not always `main`. Then diff with `base: ref` and `ref` set to that base, and with `base: head` for the uncommitted changes. If neither ref resolves, the pass did not run, and the report says so.
- When the caller gives a ref, diff with `base: ref` and `ref` set to it instead, which covers the changes from the merge base of that ref and `HEAD` to `HEAD`; the uncommitted changes are then not part of the scope. `mcp__git__diff` takes a single ref, not a range.
- Read a file's current contents with `Read`, or with `mcp__git__show_file` for another revision.
- Never search, read, print or quote a secret-bearing file (`.env`, `.env.*`, `*.env`, `.database`, any file under a `.claude/` folder, or any file the repository's local AI instructions mark as secret-bearing), and never edit one, in the pass or in any reviewer it starts. When a diff's file summary lists one, never read that patch file: diff again with `paths` set to every other file it listed. Name the secret-bearing file in the report as skipped.
- The report names the base used.

## Principles

1. Preserve behaviour: a change that alters what the code does, its output, side effects or error handling, is never applied.
2. Clarity over brevity: a shorter form that is harder to read is never applied.
3. Respect house conventions: the repository's instruction files and `CLAUDE.md` win over a reviewer's preference.

A candidate that conflicts with a rule the build-time static analyser stack enforces (Roslynator, SonarAnalyzer, Meziantou, Threading, Security Code Scan and others) or `FunFair.CodeAnalysis` enforces is dropped: the analyser's rule wins.

## Reviewers

Launch one reviewer per lens, all in parallel, as sub-agents (`Agent` with `subagent_type: general-purpose` and `model: sonnet`). Give each the diff, the principles, the secret-bearing file rule and its lens. Reviewers never edit files. Each returns only JSON: `{"findings": [{"file": "...", "old_string": "...", "new_string": "...", "rationale": "...", "confidence": "high|medium|low"}]}`, where `old_string` is copied exactly from the file's current contents and is unique in it.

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
6. Report, per file, each edit applied; then "Noticed but not applied", listing each finding dropped and why; then `Totals: applied N, deduped M, principle-rejected K, stale-anchor skips L, parse failures P`.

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

## Method

The principles, the four parallel reviewers (Reuse, Quality, Efficiency, Altitude), the apply order and the report format are defined once, in the [`credfeto-simplify` skill](../skills/simplify/SKILL.md); follow it rather than restating them here.

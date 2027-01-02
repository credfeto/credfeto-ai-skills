# Simplify

[Back to Local Instructions Index](index.md)

These rules define the `credfeto-simplify` skill and the simplify pass that uses it. They take precedence over the global instructions wherever those name the built-in `/simplify`.

## Use in Place of the Built-in `/simplify`

- Wherever the AI Review Loop's simplify phase, the Code Fixer role, the Pattern Sweep or any other instruction says to run `/simplify`, run the `credfeto-simplify` skill instead. It replaces the built-in `/simplify` outright, with no fallback to it.
- The reason is that raw git is denied in agent sessions: `credfeto-simplify` reads the change set only through the git MCP tools. Whether the built-in `/simplify` runs shell git is unconfirmed; no evidence either way has been recorded, and it is not run to find out, because it edits the working tree.
- The Code Fixer runs it, because it edits files. It never commits, pushes or asks a question; the pass runs unattended and hands its edits back to the caller.

## Scope

- Simplify only what the change adds or alters, never the whole tree.
- How to read the change set (git MCP tools only, never raw `git`), how to find the base, the caller-given ref case, and the secret-bearing file rule are defined once, in the [`credfeto-simplify` skill](../skills/simplify/SKILL.md) under Gather the Change Set; follow it rather than restating them here.
- The report names the base used.

## Method

The principles, the four parallel reviewers (Reuse, Quality, Efficiency, Altitude), the apply order and the report format are defined once, in the [`credfeto-simplify` skill](../skills/simplify/SKILL.md); follow it rather than restating them here.

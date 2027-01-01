---
name: credfeto-code-style
description: Write production code with well-chosen names instead of doc comments, only "why" inline comments, cyclomatic complexity kept below 20, cognitive complexity kept low, weak (static) connascence preferred over strong (dynamic) forms, immutable objects preferred wherever possible, async preferred over sync and never blocked on, a sort order comment above every list, and no instance ever obtained by skipping a type's constructor. Use whenever writing or reviewing production code in any language.
---

# Code Style

## Code Comments (MANDATORY)

- **Never write XMLDoc (`///`) or Javadoc (`/** */`) comments.** Code must speak for itself through well-chosen names and clear structure.
- If a doc comment feels needed to explain what something does, that is a signal the code is too complex or the names are wrong: fix the code, not the documentation.
- The only acceptable inline comments explain a non-obvious **why**: a hidden constraint, a subtle invariant, a deliberate workaround for a known bug. If removing the comment would not confuse a future reader, do not write it.
- Do not write comments that describe what the code does; well-named identifiers already do that.
- Do not reference the current task, issue, PR, or caller in comments; those belong in the commit message or PR description and rot as the codebase evolves.
- A sort order comment above a list is always required (except in MSBuild project files, which are exempt below) and is not covered by the restrictions above; see List Sort Order Comments below.

## List Sort Order Comments (MANDATORY)

Lists with no stated order collect entries wherever each author puts them, so diffs get noisy, the same list ends up ordered differently across repositories, and nothing tells a reviewer or an agent which order is correct.

- Every list in code has a comment immediately above it that states its sort order. This covers array and collection literals and initialisers, and lists in configuration files such as YAML, JSON with comments and workflow files.
- When adding, removing or editing an entry, keep the list in the order its comment states.
- When a list has no sort order comment, first look for an order the list already follows: a priority or precedence field on the entries, an order the consuming code relies on (execution or evaluation order, first match wins), or an order the surrounding code or documentation defines. If one exists, add a comment naming it and keep the list in that order; do not sort it alphabetically.
- Only when no defined order exists, add the default comment (alphabetical, ascending, case-insensitive) and sort the list to match.
- File formats that cannot hold comments, such as plain JSON, are exempt: keep whatever order the file already has.
- MSBuild project files (`.csproj`, `.fsproj`, `.vbproj`, `.props`, `.targets`) are exempt: their item lists are kept ordered by the repository's project-file tooling, so no sort order comment is added to them.

A found order, where entries are tried in priority order:

```csharp
// Sort order: Priority, highest first (first match wins)
private static readonly IReadOnlyList<IRule> Rules = [new BlockedRule(), new UrgentRule(), new DefaultRule()];
```

The default order, where nothing depends on the order:

```yaml
# Sort order: alphabetical, ascending, case-insensitive
labels:
  - bug
  - Documentation
  - enhancement
```

## Code Complexity

- Prefer clean code: readable, well-named, single-responsibility.
- Cyclomatic complexity must stay below 20 per method; refactor if it exceeds this.
- Keep cognitive complexity low; if a method is hard to read at a glance, simplify it.
- Prefer weak (static) connascence (Name, Type, Meaning) over strong (dynamic) forms (Execution, Timing, Identity); see [connascence.io](https://connascence.io/).
- Where stronger connascence is unavoidable, keep it local (within a single method or class).

## Asynchronous Code

- Prefer async over sync wherever supported.
- Never block on async operations; always await or use async continuations.
- Propagate async through the call stack; no synchronous wrappers around async operations.

## Immutability

Prefer immutable objects wherever possible, especially in async and multi-threaded code. Only break this for performance reasons when explicitly requested; note the reason in a comment.

## Constructor-Bypassing Instantiation (MANDATORY)

Never obtain an instance of a type by skipping its constructor (for example .NET `RuntimeHelpers.GetUninitializedObject`, Python `object.__new__(cls)` or JavaScript `Object.create(Cls.prototype)`), in production code or tests. The object skips its invariants and initialisation, so tests pass against an object that cannot exist in production and the real problem stays hidden.

- **P1.** Look first for a real way to build the type: a public constructor or factory, a builder, or an existing fixture or test helper.
- **P2.** In .NET, also check the org test libraries (`FunFair.Test.*`).
- **P3.** If none exists, stop and ask the human how to get a real instance, posting the question on the issue or PR and adding `Blocked`, naming this rule. In an interactive session, ask in chat first, post the question and add `Blocked` only if it is still unanswered when the session would otherwise stop, and mirror a chat answer as a comment.
- **P4.** Do not carry on, or write a workaround, until the human has answered, because a workaround written in the meantime is the shortcut this rule forbids.

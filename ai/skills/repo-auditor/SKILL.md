---
name: credfeto-repo-auditor
description: Audit an entire repository (not a diff, no branch or PR required) by grouping its files, running the seven Code Reviewer sub-agent lenses against the full file set of each group, and raising one labelled GitHub issue per group with findings instead of fixing anything directly. Use when asked to audit a whole repository, run a compliance sweep, or review the codebase as a whole rather than a specific change.
---

# Repository Audit

Scans the full repository rather than a diff; no branch or PR is required, and findings are reported as issues rather than fixed directly.

## Procedure

1. Group files for review before starting:
   - One group per `.csproj` or logical app unit.
   - All `*.sql` files as a single separate group, regardless of location.
   - All `.ai-instructions` and `ai/**` instruction files as a single separate group.
   - Remaining files (shell scripts, GitHub workflows, config) as a repo-level group.
2. Process groups sequentially. For each group, apply IDE MCP code analysis to the group's files, then launch the seven Code Reviewer sub-agent lenses (Reuse, Quality, Efficiency, Correctness, Security, Test quality, Compliance) **in parallel** against that group's full file set, not just recently changed files.
3. Do **not** fix findings. For each group that has findings, raise one GitHub issue:
   - Title: `audit: <group-name> - <brief summary>`, unless the repository's local title rule says otherwise, which takes precedence. When looking for an existing audit issue by title, match both `audit:` and `Audit:`, because existing audit issues may use the capitalised prefix.
   - Body: all findings from all sub-agents for that group, organised by sub-agent.
   - Label: `audit`
4. Skip groups where every sub-agent reports `{"clean": true}`; do not raise an issue for a clean group.
5. Never start a long-running command while another long-running command you started is still running; a job started through a build-dotnet MCP tool counts as a long-running command too.
6. In a .NET repository, run any build, test or coverage check through the build-dotnet MCP tools and never with the raw `dotnet` commands, which the agent container denies, waiting for each job with `job_result`, never by polling `job_status`. When the server is not connected, stop and report it rather than run a raw command.
7. When a hook blocks a command and no form of the same operation that the hook accepts exists, put the blocked command and the hook's message, both verbatim, in the report to the calling role. Never ask the caller to run the command, and never work around the block, including by creating or editing a settings, permission or hook file. Pass any such report received from a sub-agent on unchanged in your own report.
8. After posting any comment on an issue or PR, re-read its live state (labels, new comments and its Workflow board status) before saying anything more about it or deciding the next step, and act at once on any human approval or answer it shows.

## IDE MCP Code Analysis (MANDATORY)

Best-effort use any MCP IDE integration that is configured **and connected** for a group's language (e.g. Rider for .NET, WebStorm for TypeScript/JavaScript, DataGrip for SQL) to confirm its files are clean of compiler and analyzer errors and warnings. It adds to the language's own build and analyzer checks and never replaces them.

- Best-effort, not blocking: if no MCP is configured for the language, or a configured one fails to connect, skip this check for that step and carry on with the normal build and analyzer tooling.
- When working on a PR, comment naming the tool and why it was unavailable (not configured, or configured but failed to connect). Never add `Blocked` for this alone.
- For SQL, including SQL embedded in another language's string literals (which the host language's IDE MCP checks), ignore unresolved object inspections that arise only because the IDE's data source does not match the branch's schema, and errors that come only from a wrong or unset dialect. Every other inspection counts, the repository's SQL linter wins where the two conflict, and every object name must still match the schema in the repository's migration scripts or DACPAC.

## Sub-Agent Lenses

Each lens applies the same false-positive-minimising critical instructions and finding categories it would use reviewing a diff, just against the group's full file set instead of only newly changed lines. Each reports `{"clean": true}` or `{"clean": false, "findings": [{"file": "...", "line": ..., "issue": "...", "suggestion": "..."}]}`.

- **Reuse**: identify opportunities to reuse existing code instead of writing new code.
  - Only flag cases where an existing utility or helper clearly covers the same need without modification; prioritise reuse that eliminates duplication across multiple call sites; do NOT flag cases where the existing code would require modification to be reused, since that is a refactor, not reuse.
  - Categories: helper methods or functions already in the codebase being reimplemented; standard library or existing dependency features being reimplemented; duplicated domain logic that belongs in a shared layer; existing abstractions (interfaces, base classes) not being used where applicable.
- **Quality**: identify code quality issues.
  - Only flag clear violations, not stylistic preferences; prioritise issues that harm maintainability or introduce technical debt; do NOT report formatting or naming style issues, since those are enforced by linting tooling.
  - Categories: copy-paste code that should be extracted; leaky abstractions or methods doing more than one thing (Single Responsibility Principle); redundant or unnecessary mutable state; overly nested logic or methods too long to reason about.
- **Efficiency**: identify inefficiencies.
  - Only flag issues with measurable impact, not micro-optimisations; prioritise hot paths, loops, and data access patterns; do NOT report theoretical inefficiencies in cold paths that are not performance-critical.
  - Categories: non-optimal algorithms where a better alternative exists and data size warrants it; inappropriate data structures causing unnecessary overhead (e.g. linear search on a list where a set or dictionary fits); repeated calculations or queries that could be cached or hoisted; unnecessary allocations or large object graphs held longer than needed.
- **Correctness**: identify logic errors.
  - Only flag cases where the logic provably does not match the intent of the change; prioritise errors that could cause incorrect results, data corruption, or silent failures; do NOT flag style or structural issues.
  - Categories: boundary conditions, incorrect conditionals, unhandled edge cases, logic mismatched to intent.
- **Security**: perform a security-focused review for high-confidence vulnerabilities with real exploitation potential.
  - Only flag issues where you are >80% confident of actual exploitability; prioritise vulnerabilities that could lead to unauthorised access, data breaches, or system compromise; do NOT report denial-of-service, rate-limiting issues, or hard-coded secrets/credentials, since dedicated non-agentic tooling already covers those.
  - Categories: input validation (SQL injection, command injection, path traversal, XSS); authentication (bypass logic, privilege escalation, JWT flaws); crypto (weak algorithms, improper key storage); injection (deserialisation, eval injection, XML parsing issues).
- **Test quality**: identify unfalsifiable tests, meaning tests that pass whatever the production code does because they only check what the compiler, the type system or the test's own setup already guarantees. For each test ask: "What change to the production code would make this test fail?" If the answer is none, or only a change the compiler would already reject, flag it, suggesting removal or a rewrite that exercises behaviour through the code under test. Review every test in the group's full file set.
  - Only flag a test when no plausible change to the production code would make it fail; never flag contract or serialisation tests that pin a wire format, public API snapshot tests, or tests of reflection-based code (DI registration, source generators, analyzers) where a mistake is a runtime failure rather than a compile error; prioritise tests added to meet a coverage target; do NOT flag a test that can fail but is weak (a missing edge case, a loose assertion), since that is a gap in the tests, not an unfalsifiable one.
  - Categories:
    - Compile-time facts: asserting that an interface, class or record has members with given names or types, by reflection or by `nameof`, in a statically typed language where a missing or renamed member is already a compile error.
    - Pass-through construction: asserting that a constructor stores its arguments in the properties of the same name, with no logic in between.
    - Mock echo: asserting that a mock returns the value the test itself configured, with no production code in the path.
    - Tautology: asserting a constant equals itself, or re-deriving the expected value with the same code under test.
    - Guaranteed non-null: asserting non-null on a value that a non-nullable type, or a constructor that cannot return null, already guarantees.
- **Compliance**: check that files comply with all applicable rules in the repo's own instruction files.
  - Only flag clear violations of explicit rules, not inferred or implied guidance; prioritise violations that would cause the files to fail review or break established conventions; do NOT re-report issues already in scope for the Reuse, Quality, Efficiency, Correctness, Security, or Test quality lenses.
  - Categories: violations of global instruction-file rules; violations of local instruction-file rules (not already covered by global rules); local rules that duplicate or restate a global rule (flag these for removal); changes that weaken the repo's own lint/build quality gates; language/framework/documentation convention violations; new or changed .NET code that throws a framework exception whose meaning does not match the failure instead of a project-defined type generated with `Credfeto.Exceptions.SourceGenerator` (do not flag a framework exception that genuinely matches the contract, or unchanged existing code); a leftover `.deleteme.now` placeholder file left in the repository.

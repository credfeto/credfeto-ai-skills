---
name: credfeto-code-cleanup-commits
description: Keep dead-code removal, refactoring, incidental file cleanup, and pattern-sweep fixes in their own commits, separate from the feature or fix change, and sweep the whole repository for other occurrences of a fixed construct before moving on. Use whenever removing unreachable code, refactoring code after writing and testing it, tidying up unrelated issues in a file already being edited (unused imports, stale comments, unreachable branches, inconsistent formatting, duplicated code, code-analysis warnings or suppressions), or after fixing a bug or accepting a finding from a simplify, code-review, or security-review pass, or a human PR review comment.
---

# Code Cleanup Commit Hygiene

Dead-code removal, refactoring and incidental cleanup are committed separately from feature or fix changes, and a pattern sweep is committed separately from the fix that triggered it (except where every hit is in a file the fix already touches).

## Dead Code

- Remove unreachable code rather than writing tests around it.
- Dead/unreachable code removal is a separate commit from test changes, made after running tests on the entire handler or app; one method or function per commit.
- Shared code removal is only done once the entire codebase has 100% coverage; each removal is its own commit.

## Refactoring

- Review code after writing and testing to determine whether refactoring is needed.
- Refactoring must be a separate commit from feature/fix changes.
- Tests must pass after every refactoring commit.

## Incidental File Cleanup

- If a file already being edited for a feature or fix has issues unrelated to the current change (e.g. unused imports/usings, unreachable branches, inconsistent formatting, stale comments, duplicated code, code-analysis warnings, suppressions of code-analysis warnings, or lists missing a sort order comment, other than in MSBuild project files), clean them up so the file is the best it can be, while keeping to the project's existing standards rather than inventing new ones.
- Duplication is not limited to the file itself: if the file duplicates code found elsewhere in the repository, eliminate the duplication (e.g. extract to a shared location) as part of this cleanup.
- Resolve code-analysis warnings in the file, including pre-existing ones unrelated to the current change. Prefer removing an existing suppression by refactoring the underlying code over leaving the suppression in place. Do not add a new suppression as a way to close this out; adding one is prohibited without explicit written permission, so fix the root cause instead of suppressing, in any language. An unsuppressed finding that CI reports on the pull request is fixed even outside the files being worked on.
- Add a missing sort order comment, immediately above the list and stating its sort order, to every list in the file (except in MSBuild project files, whose item lists are kept ordered by the repository's project-file tooling, and file formats that cannot hold comments, such as plain JSON, which keep whatever order the file already has), finding the list's existing order first: look for an order the list already follows (a priority or precedence field on the entries, an order the consuming code relies on such as execution or evaluation order or first match wins, or an order the surrounding code or documentation defines), name it in the comment and keep the list in that order rather than sorting it alphabetically. Only when no defined order exists, add the default comment (alphabetical, ascending, case-insensitive) and sort the list to match. A missing comment is a cleanup type of its own, because the rule applies to every list and finding one without a comment is routine, not a defect: it is never reported as a pre-existing bug or raised as an issue.
- Commit this cleanup separately from the feature/fix change.
- If a file has multiple distinct fix types (e.g. unused imports and stale comments), fix and commit them one type at a time: each fix type is its own commit, per file.
- Tests must pass after every cleanup commit.

## Pattern Sweep (MANDATORY)

After fixing a bug, or accepting a finding from a simplify, code-review, or security-review pass, or a human PR review comment, search the entire repository for other occurrences of the same construct before moving on. A fix applied to one site while the same construct survives elsewhere is an incomplete fix.

- Search for the construct, not the symptom: the same API misuse, boundary condition, missing guard, duplicated helper, or insecure call. Use whatever search fits the construct (identifier, call shape, regular expression).
- Fix a round's findings one construct at a time; each construct is one change with one fix commit and one sweep, committed before the next construct starts. One sweep, and one sweep commit, per construct, not per finding or per occurrence: when several findings report the same construct at different sites, one sweep covers them all. Skip the sweep if a commit already in the current pull request carries a `Construct:` line for the same construct and no later commit reintroduced it; a site a later review round deliberately reverted is not reintroduced.
- Sweep in the working tree before handing off for build/test verification, so one run covers both the fix and the sweep; then commit the fix first and the sweep second, in the same pull request. Anything a fix-touched file depends on is part of the fix, not the sweep, and the committing role builds once between the two commits so the fix commit stands on its own. Exception: the simplify phase (Phase A) of the pull request review loop sweeps once after it converges rather than after each round; as the origin commits are already pushed, every hunk of that sweep goes into the sweep commit.
- The sweep record handed to a committing role is: a `Construct:` line naming the construct searched for, the finding or comment reference, and one line per file the sweep touched with why that site matches, each marked sweep-only or fix-touched (or `Swept: none` when nothing was found). The producing role appends it to its hand-off report, and every intermediate role (Code Tester, Code Reviewer, Changelog) carries it in its own report unchanged. Staging is by whole file: sweep-only files form the sweep commit; sweep hunks and covering tests in files the fix touches go into the fix commit and are listed in its body with the same rationale.
- A sweep commit changes only the matching sites and the tests that cover them. Files touched only by the sweep are exempt from Incidental File Cleanup above (a file the fix also touches follows it as normal); a bug noticed there is a pre-existing bug, not fixed silently but listed in the hand-off report, and anything else noticed there gets a GitHub issue, handled as for a pre-existing deprecation warning: check for a matching open issue first and update or reference it rather than creating a duplicate, otherwise raise a new one labelled `AI-Work`.
- Apply a sweep in full whatever its size; never stop, add `Blocked` or defer it to a follow-up issue because of its size, because the per-file rationale in the sweep commit body makes a large sweep reviewable.
- When every hit is in a file the fix already touches, there is no separate sweep commit: the fix commit body carries the `Construct:` line and per-file rationale, and the reply to the review comment cites the fix SHA. If the sweep finds nothing, the fix commit body carries the `Construct:` line and `Swept: none`; no sweep commit or extra comment is needed. A Phase A no-hit sweep has no fix commit of its own, so it is recorded in Phase A's status comment on the pull request instead.
- A sweep hit that the project's build-time static analyser stack already enforces differently is left as-is.

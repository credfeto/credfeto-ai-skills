# Upstream Sources

This file is the manifest of third-party files vendored into `ai/upstream/`. It is maintained by hand and is the only
human-owned file in `ai/upstream/`.

The `sync` job of `.github/workflows/reconcile.yml` runs `.github/scripts/sync-upstream-sources.sh`, which reads the
table below, fetches each repository at its pinned commit with no token, and mirrors every listed path into
`ai/upstream/<owner>-<repo>/<destination>`. Every other file and folder under `ai/upstream/` is removed, so the
vendored copies always match this table exactly.

Each vendored copy is identical to the upstream file except for whitespace: trailing whitespace is stripped from
every line (so CRLF line endings become LF) and the file ends with exactly one newline, which is what the
trailing-whitespace and end-of-file-fixer commit hooks would do, so a commit after a sync never changes it.

## Rules

- A pin moves only through a reviewed change to this file, so every upstream text change is visible in that pull
  request before a skill can use it.
- Every row starts and ends with `|`, and the rows follow one another with no blank line between them. A row with no
  leading `|`, or any `|` row after the table ends, is refused rather than silently dropped.
- One row per file; a folder or a symbolic link is refused. Every row for the same repository gives the same commit.
- The commit is a full 40-character lower-case hex SHA.
- Path is the file's path in the upstream repository. Destination is where it lands inside that repository's folder.
- A destination never has a `.claude`, `CLAUDE.md` or `CLAUDE.local.md` segment or a segment starting with `.git`, in
  any letter case: a vendored file must never be loaded as a live Claude Code command, skill, setting or instruction
  file, nor be read by git as its own configuration, such as a `.gitignore` or `.gitattributes`.
- Licence is the SPDX identifier of the licence that covers that file. Vendor each licence file alongside the text it
  covers.

## Sources

| Repository | Commit | Path | Destination | Licence |
| --- | --- | --- | --- | --- |
| `anthropics/claude-code-security-review` | `0c6a49f1fa56a1d472575da86a94dbc1edb78eda` | `.claude/commands/security-review.md` | `commands/security-review.md` | MIT |
| `anthropics/claude-code-security-review` | `0c6a49f1fa56a1d472575da86a94dbc1edb78eda` | `LICENSE` | `LICENSE` | MIT |
| `getsentry/skills` | `c6bfe453920f579a497019f3b03e8adbf182c32d` | `skills/security-review/SKILL.md` | `skills/security-review/SKILL.md` | CC-BY-SA-4.0 |
| `getsentry/skills` | `c6bfe453920f579a497019f3b03e8adbf182c32d` | `skills/security-review/LICENSE` | `skills/security-review/LICENSE` | CC-BY-SA-4.0 |
| `getsentry/skills` | `c6bfe453920f579a497019f3b03e8adbf182c32d` | `LICENSE` | `LICENSE` | Apache-2.0 |
| `cloudflare/security-audit-skill` | `0f8d276b99c3d6ad50bd37c919d8ee76f92c5ba9` | `skills/security-audit/DIFF-REVIEW.md` | `skills/security-audit/DIFF-REVIEW.md` | MIT |
| `cloudflare/security-audit-skill` | `0f8d276b99c3d6ad50bd37c919d8ee76f92c5ba9` | `LICENSE` | `LICENSE` | MIT |
| `agamm/claude-code-owasp` | `df5a126449e6f72ab108f672f26dbfd82eb612c1` | `.claude/skills/owasp-security/SKILL.md` | `skills/owasp-security/SKILL.md` | MIT |
| `agamm/claude-code-owasp` | `df5a126449e6f72ab108f672f26dbfd82eb612c1` | `LICENSE` | `LICENSE` | MIT |

## Notes

- `anthropics/claude-code-security-review`: the base of the `credfeto-security-review` skill. Its command file runs
  shell git when it loads, so it is vendored outside any `.claude` folder and only ever read as text.
- `getsentry/skills`: the repository is Apache-2.0 (its root `LICENSE`), but `skills/security-review/` carries its own
  `LICENSE`, which states that the skill's material derives from the OWASP Cheat Sheet Series under CC BY-SA 4.0.
  Both licence files are vendored. Because of the share-alike terms, no text from this skill is ever copied into a
  generated skill: only the ideas that
  [Vendored Upstream Sources](../local/upstream-sources.instructions.md#vendored-upstream-sources) names are used, written in the
  skill's own words, and Sentry is credited as inspiration in the skill's `THIRD-PARTY-NOTICES.md`.
- `cloudflare/security-audit-skill`: `DIFF-REVIEW.md` defines the skill's diff review mode, including reading the
  threat model from the base of the change and treating a review that did not complete as "the review did not run",
  never as "no findings".
- `agamm/claude-code-owasp`: the pinned commit is older than the default branch. At this pin the skill differs from
  the default branch only in the wording of its Reporting Format section; the pin is kept on purpose.

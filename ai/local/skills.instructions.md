# Skills Instructions

[Back to Local Instructions Index](index.md)

Load this file when creating, updating, or removing skills in [ai/skills](../skills/).

## What Skills Are

Skills are self-contained, procedural extracts of the instruction files: `.ai-instructions`, [ai/global](../global/index.md) and, where relevant, [ai/local](index.md), plus, for a skill whose registry row names them, vendored upstream files adapted as [Vendored Upstream Sources](upstream-sources.instructions.md#vendored-upstream-sources) describes. Each skill packages one repeatable workflow (e.g. collecting coverage, committing, changelog management) in the Claude Code skill format so it can be installed and auto-discovered outside this repository.

## Layout and Naming

- Each skill lives in `ai/skills/<skill>/SKILL.md`, named in exactly that case: `.github/scripts/check-no-shell-git.sh` refuses `Skill.md`, `skill.md` and any other casing, which a case-insensitive file system would still load.
- Nothing under `ai/skills` may be a symbolic link, neither a `SKILL.md` nor a skill folder nor any other file: `.github/scripts/check-no-shell-git.sh` refuses every link without following it, because the installer and Claude Code follow it and would load content the check never read.
- `SKILL.md` must start with YAML frontmatter containing exactly:
  - `name: credfeto-<skill>` - must match the installed folder name (lowercase letters, numbers, and hyphens only).
  - `description:` - imperative or third person, one paragraph, stating **what the skill does** and **when to use it** (the trigger conditions). This is the only text the model sees when deciding whether to load the skill, so triggers matter more than detail.
  - `allowed-tools:` only when that skill's adaptation rules under [Vendored Upstream Sources](upstream-sources.instructions.md#vendored-upstream-sources) require it, listing exactly the tools those rules name, because it pre-approves those tools whenever the skill runs.
- Supporting files (scripts, templates) may sit alongside `SKILL.md` in the same folder and are installed with it.
- [install](../skills/install) installs every folder containing a `SKILL.md` into `~/.claude/skills/credfeto-<skill>` and removes any skill it installed on an earlier run (recorded in `~/.claude/skills/.credfeto-ai-skills-skills`) that no longer has a source folder, leaving other `credfeto-*` skills alone. With `--system` it does the same in the managed folder `/etc/claude-code/.claude/skills` using `sudo`, keeping a separate manifest there. It discovers skills automatically: adding a new skill requires no installer change.

## Generation Rules

1. **Skills are generated from instruction files - the instruction files are the source of truth.** Never invent rules in a skill that do not exist in an instruction file; if a rule is missing, add it to the instruction file first (following the source routing rules in `ai/global/task-workflow.instructions.md`), then regenerate the skill.
2. **Skills must be self-contained.** They are installed to `~/.claude/skills`, outside any repository, so they must not contain repo-relative links to `ai/global` or `ai/local` files. Inline everything the skill needs, including any helper scripts (e.g. the git identity check).
3. **Extract procedures, not categories.** A skill is a workflow with a clear trigger ("about to commit", "collecting coverage"), not a dump of a whole instruction file. One instruction file may feed several skills; one skill may draw from several instruction files.
4. **Keep MANDATORY markers and never-do rules verbatim in intent.** Wording may be adapted for the skill context, but no rule may be weakened, dropped, or contradicted.
5. **A skill contains only what its source instruction files state.** No rule, instruction or wording may appear in a skill without a source. When a source stops requiring something, remove that requirement from the skill and reword the surrounding text so it reads as if the requirement had never existed; a skill is the current rule set, so it carries no notes about what was removed.
6. All of a skill's own prose must be UK English, consistent with `ai/global/language.instructions.md`, and every `SKILL.md` must pass `markdownlint`; the reconcile workflow fails the run otherwise. Text kept word for word from a vendored upstream source is not the skill's own prose: see [Vendored Upstream Sources](upstream-sources.instructions.md#vendored-upstream-sources).
7. Shell scripts in `ai/skills` must follow `ai/global/shell-scripts.instructions.md` - `#!/bin/sh` preferred, `shellcheck` and `checkbashisms` clean, and the `die`/`success`/`info` output helpers.
8. **A skill may name vendored upstream files under `ai/upstream/` as sources.** Its registry row lists each one by path, and on every run the reconcile agent regenerates the skill from those files as adapted by that skill's rules under [Vendored Upstream Sources](upstream-sources.instructions.md#vendored-upstream-sources). Those adaptation rules count as source instruction text for rules 1 and 5, so text taken from a vendored file has a source; nothing else from that file may appear in the skill. This lets a skill reuse a maintained third-party method while the pin in `ai/upstream/sources.md` keeps every upstream change behind a reviewed pull request.

## Vendored Upstream Sources

The adaptation rules for every skill that names a file under `ai/upstream/` as a source, including each such skill's own rules, live in [upstream-sources.instructions.md](upstream-sources.instructions.md), which no reconcile agent may edit, so they change only through a reviewed pull request. Load and follow that file for such a skill; where it conflicts with this file, it wins.

A pull request that changes the `ai/skills/<skill>/SKILL.md` of a skill with a `### <skill>` section in that file must change that section too: the required `check-vendored-skill-rules` check ([pull-request-check-vendored-skills.yml](../../.github/workflows/pull-request-check-vendored-skills.yml), running `.github/scripts/check-vendored-skill-rules.sh`) compares the section at the merge base and at the pull request's head, and fails with an error on the skill file when only the skill changed, because a hand edit the rules do not record is lost the next time the skill is regenerated. Record the change in the skill's section rather than editing the skill alone. Every `###` heading in that file must be a skill folder name under `ai/skills/`, because the check reads each one as the skill whose rules follow and fails on any other heading text.

- **`reconcile-only` label override:** add the `reconcile-only` label to a pull request that only re-applies the recorded rules to a vendored skill without changing them; the check then passes without comparing anything.
- Pull requests opened by `skills-reconciler[bot]` or `agents-reconciler[bot]` are exempt in the same way.

## Update Rules

- **When a source instruction file changes, update the affected skills in the same branch** - treat a stale skill the same as failing CI. Use the registry below to find which skills are affected.
- **When adding or removing a skill**, update the registry below and re-run `ai/skills/install` locally to verify installation. Removing a skill deletes its whole `ai/skills/<skill>/` folder; nothing else in `ai/skills` (in particular `install`) is removed with it.
- When reviewing skills, diff them against their source instruction files; if a skill and its source disagree, the instruction file wins - regenerate the skill.
- Skill changes follow the normal rules: commit on a branch (never `main`), conventional commit message, push after every commit. Skill changes **do** get changelog entries - see [changelog.instructions.md](changelog.instructions.md), which overrides the global AI-instruction-files skip rule for this repository.

## Skill Registry

| Skill | Installed as | Source instruction files |
| --- | --- | --- |
| [pre-work-healthcheck](../skills/pre-work-healthcheck/SKILL.md) | `credfeto-pre-work-healthcheck` | `git.instructions.md`, `git-rebasing.instructions.md`, `dotnet.instructions.md`, `task-workflow.instructions.md`, `coverage-ratchet.instructions.md`, `code-quality.instructions.md` |
| [changelog](../skills/changelog/SKILL.md) | `credfeto-changelog` | `ai/global/changelog.instructions.md`, `dotnet.instructions.md`, `task-workflow.instructions.md` |
| [dotnet-coverage](../skills/dotnet-coverage/SKILL.md) | `credfeto-dotnet-coverage` | `dotnet.instructions.md`, `task-workflow.instructions.md`, `code-quality.instructions.md` |
| [dotnet-publish](../skills/dotnet-publish/SKILL.md) | `credfeto-dotnet-publish` | `dotnet.instructions.md` |
| [dotnet-test-patterns](../skills/dotnet-test-patterns/SKILL.md) | `credfeto-dotnet-test-patterns` | `dotnet.instructions.md`, `dotnet.examples.md`, `code-quality.instructions.md` |
| [dotnet-owned-packages](../skills/dotnet-owned-packages/SKILL.md) | `credfeto-dotnet-owned-packages` | `dotnet-owned-packages.instructions.md` |
| [dotnet-dead-framework-guards](../skills/dotnet-dead-framework-guards/SKILL.md) | `credfeto-dotnet-dead-framework-guards` | `dotnet.instructions.md` |
| [dotnet-nuget-vulnerability-suppression](../skills/dotnet-nuget-vulnerability-suppression/SKILL.md) | `credfeto-dotnet-nuget-vulnerability-suppression` | `dotnet.instructions.md` |
| [dotnet-exception-generation](../skills/dotnet-exception-generation/SKILL.md) | `credfeto-dotnet-exception-generation` | `dotnet.instructions.md`, `dotnet-owned-packages.instructions.md` |
| [dotnet-mutation-testing](../skills/dotnet-mutation-testing/SKILL.md) | `credfeto-dotnet-mutation-testing` | `dotnet.instructions.md`, `dotnet.examples.md`, `code-quality.instructions.md` |
| [coverage-ratchet](../skills/coverage-ratchet/SKILL.md) | `credfeto-coverage-ratchet` | `coverage-ratchet.instructions.md`, `dotnet.instructions.md`, `agent-roles.instructions.md`, `task-workflow.instructions.md`, `code-quality.instructions.md` |
| [git-commit](../skills/git-commit/SKILL.md) | `credfeto-git-commit` | `git.instructions.md`, `git-commits.instructions.md`, `git-rebasing.instructions.md`, `git.examples.md`, `language.instructions.md`, `task-workflow.instructions.md`, `agent-roles.instructions.md`, `code-quality.instructions.md`, `ai/local/simplify.instructions.md` (a Phase A sweep follows `credfeto-simplify` in place of `/simplify`) |
| [git-branch](../skills/git-branch/SKILL.md) | `credfeto-git-branch` | `.ai-instructions`, `git.instructions.md`, `git-rebasing.instructions.md`, `task-workflow.instructions.md`, `agent-roles.instructions.md`, `code-quality.instructions.md`, `coverage-ratchet.instructions.md` |
| [git-rebase](../skills/git-rebase/SKILL.md) | `credfeto-git-rebase` | `.ai-instructions`, `git.instructions.md`, `git-rebasing.instructions.md`, `agent-roles.instructions.md`, `code-quality.instructions.md`, `coverage-ratchet.instructions.md` |
| [pr-sync](../skills/pr-sync/SKILL.md) | `credfeto-pr-sync` | `task-workflow.instructions.md`, `git.instructions.md`, `github-cli.instructions.md`, `agent-roles.instructions.md` |
| [github-issue](../skills/github-issue/SKILL.md) | `credfeto-github-issue` | `git.instructions.md`, `task-workflow.instructions.md`, `github-cli.instructions.md`, `agent-roles.instructions.md` |
| [github-cli-pitfalls](../skills/github-cli-pitfalls/SKILL.md) | `credfeto-github-cli-pitfalls` | `github-cli.instructions.md`, `claude-hooks.instructions.md` |
| [github-workflows](../skills/github-workflows/SKILL.md) | `credfeto-github-workflows` | `github-workflows.instructions.md`, `github-workflows.examples.md`, `git-rebasing.instructions.md`, `code-quality.instructions.md`, `agent-roles.instructions.md`, `coverage-ratchet.instructions.md`, `dotnet.instructions.md` |
| [shell-scripts](../skills/shell-scripts/SKILL.md) | `credfeto-shell-scripts` | `shell-scripts.instructions.md`, `shell-scripts.examples.md` |
| [firewall-rules](../skills/firewall-rules/SKILL.md) | `credfeto-firewall-rules` | `shell.firewall.instructions.md`, `shell.firewall.examples.md` |
| [sql-schema-change](../skills/sql-schema-change/SKILL.md) | `credfeto-sql-schema-change` | `sql.instructions.md`, `sql.examples.md` |
| [npm-packages](../skills/npm-packages/SKILL.md) | `credfeto-npm-packages` | `npm.instructions.md`, `git.instructions.md`, `git-rebasing.instructions.md`, `packages.instructions.md`, `task-workflow.instructions.md`, `code-quality.instructions.md`, `coverage-ratchet.instructions.md` |
| [performance-benchmarking](../skills/performance-benchmarking/SKILL.md) | `credfeto-performance-benchmarking` | `performance.instructions.md`, `dotnet.instructions.md` |
| [docker](../skills/docker/SKILL.md) | `credfeto-docker` | `docker.instructions.md` |
| [docker-rootless-podman-systemd](../skills/docker-rootless-podman-systemd/SKILL.md) | `credfeto-docker-rootless-podman-systemd` | `docker-rootless-podman-systemd.instructions.md` |
| [readme-documentation](../skills/readme-documentation/SKILL.md) | `credfeto-readme-documentation` | `documentation.instructions.md` |
| [deprecation-handling](../skills/deprecation-handling/SKILL.md) | `credfeto-deprecation-handling` | `code-quality.instructions.md` |
| [code-cleanup-commits](../skills/code-cleanup-commits/SKILL.md) | `credfeto-code-cleanup-commits` | `code-quality.instructions.md` |
| [secure-coding](../skills/secure-coding/SKILL.md) | `credfeto-secure-coding` | `security.instructions.md`, `code-quality.instructions.md`, `tool-preferences.instructions.md` |
| [error-handling](../skills/error-handling/SKILL.md) | `credfeto-error-handling` | `error-handling.instructions.md` |
| [structured-logging](../skills/structured-logging/SKILL.md) | `credfeto-structured-logging` | `logging.instructions.md`, `dotnet.instructions.md` |
| [api-http-tests](../skills/api-http-tests/SKILL.md) | `credfeto-api-http-tests` | `api.instructions.md` |
| [gitignore-management](../skills/gitignore-management/SKILL.md) | `credfeto-gitignore-management` | `gitignore.instructions.md` |
| [dependency-selection](../skills/dependency-selection/SKILL.md) | `credfeto-dependency-selection` | `packages.instructions.md`, `git-rebasing.instructions.md` |
| [python](../skills/python/SKILL.md) | `credfeto-python` | `python.instructions.md`, `code-quality.instructions.md` |
| [learnings-capture](../skills/learnings-capture/SKILL.md) | `credfeto-learnings-capture` | `learnings.instructions.md`, `learnings.examples.md` |
| [long-running-commands](../skills/long-running-commands/SKILL.md) | `credfeto-long-running-commands` | `task-workflow.instructions.md`, `claude-hooks.instructions.md`, `agent-roles.instructions.md`, `github-cli.instructions.md` |
| [numbering-conventions](../skills/numbering-conventions/SKILL.md) | `credfeto-numbering-conventions` | `task-workflow.instructions.md` |
| [agent-routing](../skills/agent-routing/SKILL.md) | `credfeto-agent-routing` | `task-workflow.instructions.md`, `agent-roles.instructions.md` |
| [issue-plan-approval](../skills/issue-plan-approval/SKILL.md) | `credfeto-issue-plan-approval` | `agent-roles.instructions.md`, `task-workflow.instructions.md` |
| [pr-review-loop](../skills/pr-review-loop/SKILL.md) | `credfeto-pr-review-loop` | `agent-roles.instructions.md`, `coverage-ratchet.instructions.md`, `code-quality.instructions.md`, `task-workflow.instructions.md`, `dotnet.instructions.md`, `ai/local/simplify.instructions.md` (the simplify phase runs `credfeto-simplify` in place of `/simplify`) |
| [code-reviewer-subagents](../skills/code-reviewer-subagents/SKILL.md) | `credfeto-code-reviewer-subagents` | `agent-roles.instructions.md`, `task-workflow.instructions.md`, `github-cli.instructions.md`, `code-quality.instructions.md`, `dotnet.instructions.md` |
| [code-writer](../skills/code-writer/SKILL.md) | `credfeto-code-writer` | `agent-roles.instructions.md`, `task-workflow.instructions.md`, `code-quality.instructions.md`, `dotnet.instructions.md`, `ai/local/simplify.instructions.md` (the simplify phase runs `credfeto-simplify` in place of `/simplify`) |
| [code-tester](../skills/code-tester/SKILL.md) | `credfeto-code-tester` | `agent-roles.instructions.md`, `task-workflow.instructions.md`, `code-quality.instructions.md`, `dotnet.instructions.md` |
| [code-fixer](../skills/code-fixer/SKILL.md) | `credfeto-code-fixer` | `agent-roles.instructions.md`, `github-cli.instructions.md`, `task-workflow.instructions.md`, `dotnet.instructions.md`, `code-quality.instructions.md`, `git-rebasing.instructions.md`, `ai/local/simplify.instructions.md` (the simplify phase runs `credfeto-simplify` in place of `/simplify`) |
| [repo-auditor](../skills/repo-auditor/SKILL.md) | `credfeto-repo-auditor` | `agent-roles.instructions.md`, `code-quality.instructions.md` |
| [ci-debugger](../skills/ci-debugger/SKILL.md) | `credfeto-ci-debugger` | `agent-roles.instructions.md`, `task-workflow.instructions.md`, `code-quality.instructions.md`, `git-commits.instructions.md` |
| [dependency-updater](../skills/dependency-updater/SKILL.md) | `credfeto-dependency-updater` | `agent-roles.instructions.md`, `ai/global/changelog.instructions.md`, `task-workflow.instructions.md` |
| [ci-monitor](../skills/ci-monitor/SKILL.md) | `credfeto-ci-monitor` | `agent-roles.instructions.md`, `github-cli.instructions.md`, `task-workflow.instructions.md`, `tool-preferences.instructions.md`, `communication.instructions.md` |
| [coding-researcher](../skills/coding-researcher/SKILL.md) | `credfeto-coding-researcher` | `agent-roles.instructions.md`, `task-workflow.instructions.md`, `tool-preferences.instructions.md`, `communication.instructions.md` |
| [language-conventions](../skills/language-conventions/SKILL.md) | `credfeto-language-conventions` | `language.instructions.md` |
| [code-style](../skills/code-style/SKILL.md) | `credfeto-code-style` | `code-quality.instructions.md`, `agent-roles.instructions.md` |
| [dotnet-coding-conventions](../skills/dotnet-coding-conventions/SKILL.md) | `credfeto-dotnet-coding-conventions` | `dotnet.instructions.md`, `code-quality.instructions.md`, `agent-roles.instructions.md` |
| [dotnet-analyzer-conflicts](../skills/dotnet-analyzer-conflicts/SKILL.md) | `credfeto-dotnet-analyzer-conflicts` | `analyzer-conflicts.instructions.md`, `dotnet.instructions.md`, `git.instructions.md`, `git.examples.md`, `agent-roles.instructions.md`, `github-cli.instructions.md` |
| [dotnet-nullable-and-warnings](../skills/dotnet-nullable-and-warnings/SKILL.md) | `credfeto-dotnet-nullable-and-warnings` | `dotnet.instructions.md` |
| [claude-hooks](../skills/claude-hooks/SKILL.md) | `credfeto-claude-hooks` | `claude-hooks.instructions.md`, `tool-preferences.instructions.md`, `git.instructions.md`, `github-cli.instructions.md`, `agent-roles.instructions.md` |
| [tool-preferences](../skills/tool-preferences/SKILL.md) | `credfeto-tool-preferences` | `tool-preferences.instructions.md` |
| [human-communication](../skills/human-communication/SKILL.md) | `credfeto-human-communication` | `communication.instructions.md` |
| [ide-mcp-code-analysis](../skills/ide-mcp-code-analysis/SKILL.md) | `credfeto-ide-mcp-code-analysis` | `code-quality.instructions.md` |
| [sarif-summary-findings](../skills/sarif-summary-findings/SKILL.md) | `credfeto-sarif-summary-findings` | `code-quality.instructions.md`, `analyzer-conflicts.instructions.md`, `git.instructions.md`, `git.examples.md` |
| [codegraph](../skills/codegraph/SKILL.md) | `credfeto-codegraph` | `codegraph.instructions.md`, `tool-preferences.instructions.md` |
| [cloudformation](../skills/cloudformation/SKILL.md) | `credfeto-cloudformation` | `cloudformation.instructions.md` |
| [security-review](../skills/security-review/SKILL.md) | `credfeto-security-review` | `ai/local/upstream-sources.instructions.md`, `ai/global/tool-preferences.instructions.md`, `ai/upstream/anthropics-claude-code-security-review/commands/security-review.md`, `ai/upstream/cloudflare-security-audit-skill/skills/security-audit/DIFF-REVIEW.md`, `ai/upstream/agamm-claude-code-owasp/skills/owasp-security/SKILL.md`, `ai/upstream/getsentry-skills/skills/security-review/SKILL.md` |
| [code-review](../skills/code-review/SKILL.md) | `credfeto-code-review` | `agent-roles.instructions.md`, `tool-preferences.instructions.md`, `github-cli.instructions.md`, `ai/local/upstream-sources.instructions.md` (the `credfeto-security-review` gathering rules it shares) |
| [simplify](../skills/simplify/SKILL.md) | `credfeto-simplify` | `ai/local/simplify.instructions.md`, `tool-preferences.instructions.md`, `agent-roles.instructions.md` |
| [instruction-maintenance](../skills/instruction-maintenance/SKILL.md) | `credfeto-instruction-maintenance` | `.ai-instructions`, `index.md`, `ai/local/index.md`, `learnings.instructions.md`, `learnings.examples.md`, `task-workflow.instructions.md`, `git.instructions.md`, `git.examples.md`, `github-cli.instructions.md` |

## Installation

```bash
./ai/skills/install
```

Installs (or reinstalls, replacing any previous copy) every skill into `~/.claude/skills/credfeto-<skill>`, records the installed names in the manifest `~/.claude/skills/.credfeto-ai-skills-skills`, and removes every skill listed in the previous manifest whose source folder no longer exists. Only skills it installed itself are removed, so other `credfeto-*` skills are left alone; on the first run there is no manifest, so nothing is removed. A complete run replaces the manifest with exactly the skills it installed. A run that fails part-way adds the skills it had already installed to the previous record instead, so a later run still removes them once their source folders are gone. The root `./install` script runs this and then the agents installer.

With `--system` (`./ai/skills/install --system`, or `./install --system` for skills and agents together), it installs into the managed folder `/etc/claude-code/.claude/skills/credfeto-<skill>` so every user on the machine gets the skills, keeping its manifest in that folder, separate from the one in `~/.claude/skills`. It runs every read and write inside the managed folder through `sudo` unless it already runs as root, because the folder may not be readable by the invoking user, and fails if neither is available. It makes the installed files world-readable and leaves any copies in `~/.claude/skills` untouched. Any other argument is an error.

## Automated Reconciliation

The [reconcile workflow](../../.github/workflows/reconcile.yml) runs every day, and on any push to `main` that changes the workflow, `ai/agents/config.yaml`, `ai/upstream/sources.md` or a local action or script it depends on, and reconciles **all** skills against the current instruction files (not just recent diffs: reconciliation is idempotent and self-healing).

- Its `sync` job first mirrors `.ai-instructions` and `ai/global/` from `credfeto/cs-template` and pushes any drift on its own, so skills are always reconciled against current upstream instructions rather than a stale local copy; `ai/local` is repo-specific and is never touched by this sync.
- The `sync` job then mirrors the third-party files listed in [ai/upstream/sources.md](../upstream/sources.md) into `ai/upstream/<owner>-<repo>/` with `.github/scripts/sync-upstream-sources.sh` and pushes any drift the same way.
  Each source is fetched anonymously at the commit its row pins, and the files stay identical to upstream except for whitespace: the script strips trailing whitespace from every line (so CRLF becomes LF) and ends each file with exactly one newline, as the trailing-whitespace and end-of-file-fixer commit hooks would, so a commit after a sync never changes the vendored files.
  Only `sources.md` is edited by hand: a pin moves only through a reviewed change to it, so upstream text reaches a skill only after review.
  `ai/upstream` lies outside the paths the reconcile agents may change, and no vendored file may sit under a `.claude`, `CLAUDE.md` or `CLAUDE.local.md` segment or a segment starting with `.git` (in any letter case), so a vendored command, skill or instruction file is only ever read as text, never loaded, and git never reads a vendored `.gitignore` or `.gitattributes` as configuration.
- The `skills-agent` job checks out the commit `sync` finished on and runs Claude Code, which regenerates stale skills, creates newly qualifying ones, removes orphaned ones (it may only delete skill folders), updates the registry and adds changelog entries. It must examine every skill folder, with no spot checks or sampling, and end its final response with the name of every skill folder it examined, one per line, between lines `RECONCILED-BEGIN` and `RECONCILED-END`; the step fails unless that list exactly matches the skill folders at the checked-out commit, as checked by `.github/scripts/check-reconciled-names.sh`. The job holds no push token, and its only product is a patch artifact.
- The `skills-apply` job checks out the branch afresh, fails unless the branch is still on the commit the patch was made from, and validates the patch as untrusted data before applying it.
  Every file the patch adds, changes or deletes must be a regular non-executable text file whose name uses only ASCII letters, digits and `._/@+-`, inside `ai/skills`, `ai/local/skills.instructions.md` or `CHANGELOG.md`, and never `ai/skills/install`, `.github`, a path with a `.git*` segment or a path with a `CLAUDE.md` or `CLAUDE.local.md` segment (in any letter case); a deletion must lie inside an `ai/skills/<skill>/` folder.
  As a best-effort extra layer, it also rejects a patch whose file headers or added lines contain the literal prefix that every Claude token starts with; that check matches only that literal prefix, so it does not stop an encoded or split token.
  One guard, `.github/scripts/check-registry-upstream-sources.sh`, fails unless each skill's registry row names the same set of `ai/upstream/` files as that skill's section in [upstream-sources.instructions.md](upstream-sources.instructions.md), and a row that names any also names `ai/local/upstream-sources.instructions.md`; a row naming `ai/upstream/` files with no section, or a section naming them with no row, fails it too, so an edited row cannot make a skill draw on an upstream file the reviewed rules do not cover.
  It then runs the guard, lint and changelog checks and pushes the result directly to `main`, an owner-sanctioned exception to the never-commit-to-`main` rule, chosen for transparency.

The validator deliberately rejects binary, executable, symlink and non-ASCII-named files, because no legitimate reconciliation creates one; this limits only what the automated run may push, and the guard actions do not rely on that restriction, so they still pass or fail correctly on any file name a human commits.

`SOURCE_PUSH_TOKEN` reaches only the steps that push, through a credential helper in that step's environment, and the presence check that starts the `sync` job before anything is checked out; no checkout uses or persists it. The agent job needs the `CLAUDE_CODE_OAUTH_TOKEN` repository secret; setup steps are documented in comments at the top of the workflow file.

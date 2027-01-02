<!-- Globally Maintained -->
# Local instructions

This is an index of local instructions that apply to just this project.

* Ensure consistency across this file with respect to the global instructions.
* This file should be considered an index of local instructions.
* Each file other than this one should be named in the format `<category>.instructions.md` where `<category>` is the category of the file and all related rules should be listed there.
* `<category>.instructions.md` files should be placed in this directory.
* `<category>.instructions.md` files should maintain a backlink to this file.
* If this is the [git@github.com:credfeto/cs-template.git](https://github.com/credfeto/cs-template) repository, this folder should not have any other instructions than this file.
* This file should not be modified in [git@github.com:credfeto/cs-template.git](https://github.com/credfeto/cs-template), but can be modified in forks and other repositories as needed.
* The rules above this point in the file should be considered global rules.

## Instruction Files
<!-- Locally Maintained -->
| File | Load When | Covers |
| --- | --- | --- |
| [changelog.instructions.md](changelog.instructions.md) | Making any change in this repository | Overrides the global AI-instruction-files skip rule - every change here requires a changelog entry |
| [skills.instructions.md](skills.instructions.md) | Creating, updating, or removing skills in `ai/skills/` | Skill format, generation from instruction files and vendored upstream sources (whose adaptation rules live in `upstream-sources.instructions.md`), update/sync rules, skill registry, installer |
| [upstream-sources.instructions.md](upstream-sources.instructions.md) | Creating, updating, removing or reconciling a skill that names a vendored file under `ai/upstream/` as a source | The adaptation rules for vendored upstream files, general and per skill; no reconcile agent may edit this file |
| [simplify.instructions.md](simplify.instructions.md) | Running a simplify pass, or the AI Review Loop's simplify phase, or creating or updating the `credfeto-simplify` skill | The `credfeto-simplify` skill that replaces the built-in `/simplify`: diff-only scope through the git MCP tools, the reuse, quality, efficiency and altitude reviewers, and how their edits are applied |
| [agents.instructions.md](agents.instructions.md) | Creating, updating, or removing agents in `ai/agents/`, or editing `ai/agents/config.yaml` | Agent format, `config.yaml`, generation from instruction files, agent contracts, update/sync rules, agent registry, installer |

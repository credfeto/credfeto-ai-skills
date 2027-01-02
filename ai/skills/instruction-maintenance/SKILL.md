---
name: credfeto-instruction-maintenance
description: Add or change AI instruction and memory files correctly, covering where a change belongs, the consistency check across all instruction files and indexes, how a rule is written, keeping the index current, committing on a branch, the matching knowledge-base note, and escalating template rule gaps. Use when asked to remember something, when something is learned during work, when adding, changing, reorganising or removing an instruction rule or file, or when a gap in the global template rules is found.
---

# Instruction File Maintenance

## Where Instructions Live (MANDATORY)

- Rather than writing to your own memory, write to the appropriate instruction file referred to by `.ai-instructions`, so all instructions are stored in a single place. Create AI instructions in markdown files in `ai/local`.
- Whenever an instruction to remember something is given, update the appropriate memory file and its index.
- If you learn something while doing work, update the memory file and its index so it is retained, and commit the change with a clear commit message.
- `ai/global` is maintained in `credfeto/cs-template`, its canonical source: all edits must originate there. `.ai-instructions` should only be edited there too.
- Local instructions take precedence over global instructions. If local memory and `.ai-instructions` are inconsistent, stop and ask for clarification.

## Routing a Change (MANDATORY)

- Changes to shared global instruction files (`ai/global/**`): raise an issue in `credfeto/cs-template`.
- Changes specific to FunFair server projects: raise an issue in `funfair-tech/funfair-server-template` instead.
- Otherwise, make the change directly in the current repository.

## Template Rule Gaps (Non-Template Repositories)

When working outside `credfeto/cs-template` and a gap in the global template rules is found:

- **P1.** Do not apply the change locally.
- **P2.** Create an issue in `credfeto/cs-template` with `mcp__cfwf__issue_create`, with `priority` `Medium`, `labels` `["AI-Work"]` and no assignee. The title is `prefix: text` or `prefix(name): text`, with the prefix and name in lower case; a local title rule takes precedence where one exists, otherwise use the prefix a specific global rule gives, or failing that a Conventional Commits type that matches the work. The issue must be on the Workflow project board linked to that repository immediately after creation; `mcp__cfwf__issue_create` puts it there itself, as Not Started, so there is nothing more to run.
- **P3.** Include the source repository, the current behaviour or gap, the proposed rule text and the reason for template propagation. When raising the issue autonomously, search open and closed issues covering the same topic first, do not create duplicates, and add `Blocked` immediately after creating it, with `mcp__cfwf__issue_block` (`repo`, `issue`, `body`), which posts the explanation, citing the instruction that requires the stop, then adds the label. When a human explicitly asked for the issue, do not add `Blocked`; ask for the priority label instead and apply it with `priority` on `mcp__cfwf__issue_edit`.
- **P4.** Note the issue URL in any relevant commit or PR description.
- **P5.** Continue work without waiting for the template issue to be resolved.

## Files and Indexes

- Rule files are named `<category>.instructions.md` and code reference files `<category>.examples.md`. All rules for a category are listed in its file.
- Every file maintains a backlink to its index.
- Keep the index up to date when adding or removing files.
- In `credfeto/cs-template`, `ai/local` holds no instruction files other than its index.
- `ai/local/index.md` is not modified in `credfeto/cs-template`, but other repositories may modify it as needed. The rules above its `Instruction Files` heading are global rules.

## Check Consistency (MANDATORY)

Whenever adding a new rule:

- Read every existing instruction file and the index and check for consistency.
- Update anything that conflicts with, duplicates, or is made stale by the new rule.
- Take the opportunity to reorganise how rules are categorised: split files that have grown too broad, merge files that cover the same topic, and rename files whose category label no longer fits. Apply this in whichever of `ai/global` or `ai/local` is relevant to the current work.

## Writing a Rule (MANDATORY)

- Write each instruction as the current rule and the reason it holds.
- Do not narrate history: what an earlier version of a tool or rule did, or the incident that prompted the change. Put that in the commit message or the knowledge-base learning note instead.
- Never reference an issue or pull request, past or present, in this repository or any other, from an instruction (`#123`, `owner/repo#123` or a URL to one). The only exception is when the instruction itself tells the agent to add content to that issue or pull request.
- If a memory file's description diverges from the source code, update it to reflect the code.
- If there is a massive difference between memory and the instruction files, stop and ask for clarification.

## Numbered Lists and Step References (MANDATORY)

- Label assumptions with a lower-case alpha sequence (`a.`, `b.`), open questions `Q1.`, `Q2.` and plan or procedure steps `P1.`, `P2.`. A committed instruction file with self-contained procedures numbers each list from `P1`.
- Present labelled items in a list or table in ascending label order, never regrouped out of sequence, because a reader scanning for the last label assumes the list ends there. To group items, add a column or tag for the group rather than reordering the rows.
- In committed Markdown files, write `P`, `Q` and alpha steps as bullets with a bold label (`- **P1.** text`), never as literal ordered-list markers, so nested content stays attached to its step. Indent nested content 2 spaces under a `-` marker. Never use `P0`.
- Never reference a step by its number from another list or file. Give the target step a named anchor, `<a id="...">`, inline at the start of its text and named after its content, and link to it. A reference to a sibling step within the same list needs no anchor.
- CI fails a PR that starts a list item with a literal numbered marker in `ai/global/*.instructions.md` or `.ai-instructions`, or that leaves a named anchor under `ai/` with no incoming link or a `#fragment` link with no matching heading or anchor. Fix the Markdown rather than working around the check.

## Committing (MANDATORY)

- Commit memory file updates on a branch, never directly to `main`.
- If the update relates to a code change, commit it on the same branch as that change.
- For purely administrative updates (reorganising or correcting existing instructions), create a dedicated branch.
- When rebasing from `main`, take the current branch's changes and merge the changes from `main` into the current fileset.
- Run every git operation through the git MCP tools (`mcp__git__*`); the raw `git` command line is denied. If the server is not connected, or is bound to another repository, stop and report it.
- Rename an instruction file with `mcp__git__mv` and delete one with `mcp__git__rm`, never plain `mv` or `rm`.

## Knowledge-Base Note (MANDATORY)

Whenever a memory file is updated to record a new learning, also record a human-readable note in the knowledge-base MCP (the `kb` server, tools `mcp__kb__*`):

- Search for an existing note on the same thing and update it instead of adding a duplicate.
- Write plain prose, titled `learning: <description>`: what was learned, why it mattered and what prompted it. Explain it as you would to a person unfamiliar with the AI rule files, without instruction-file rule syntax. Never copy rule wording into the note; memory files stay in AI-rule format and notes in human prose.
- Name the note's title in the commit message that updates the memory file.
- If the server is not connected, put the note text in your hand-off or final report.
- Never open issues or pull requests in `credfeto/credfeto-notes`: it is curated by hand.

Add the note with the knowledge-base server's note tool, using this title and body:

```text
Title: learning: <short, human-readable description of what was learned>

**Context**: <repo and task where this came up>

**What we learned**: <plain-language explanation, no rule-file syntax>

**Why it matters**: <impact; what it prevents or improves going forward>
```

## After Instructions Change

- Re-evaluate memory against the changed files.
- Re-evaluate all open branches and PRs against the new rules, and fix any non-compliance before continuing, treating it the same as a CI failure.

#!/usr/bin/env bats
# shellcheck shell=bash
# shellcheck disable=SC2016 # the backticks in the skill text are literal characters, not command substitution
# Covers .github/scripts/check-no-shell-git.sh, which fails when a skill holds
# a !`command` line or a code block fenced with ```! or ~~~! (each run as a
# shell command when the skill loads), or frontmatter outside the script's
# allow-lists: an unlisted key or tool, any Bash grant, or a YAML feature the
# scan does not understand. Each case builds its skills in a temporary folder, so the real
# ai/skills is only read by the last two cases.

bats_require_minimum_version 1.5.0

setup() {
    REPO_DIR="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
    SCRIPT="${REPO_DIR}/.github/scripts/check-no-shell-git.sh"
    SKILLS="${BATS_TEST_TMPDIR}/skills"
    mkdir -p "${SKILLS}"
}

# write_skill <folder> <frontmatter> <body>
write_skill() {
    mkdir -p "${SKILLS}/$1"
    printf -- '---\n%s\n---\n\n# Skill\n\n%s\n' "$2" "$3" > "${SKILLS}/$1/SKILL.md"
}

assert_passes() {
    run sh "${SCRIPT}" "$@"
    [ "${status}" -eq 0 ]
    [[ "${output}" == *"No skill runs a shell command on load or strays outside the frontmatter allow-lists"* ]]
}

assert_fails_with() {
    local expected="$1"
    shift
    run sh "${SCRIPT}" "$@"
    [ "${status}" -ne 0 ]
    [[ "${output}" == *"${expected}"* ]]
}

# fake_command <name> <body>: puts a <name> on PATH ahead of the real one that runs <body> instead.
fake_command() {
    mkdir -p "${BATS_TEST_TMPDIR}/bin"
    printf '#!/bin/sh\n%s\n' "$2" > "${BATS_TEST_TMPDIR}/bin/$1"
    chmod +x "${BATS_TEST_TMPDIR}/bin/$1"
    PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
}

@test "a skill with no shell command and no Bash grant passes" {
    write_skill clean 'name: credfeto-clean
description: A clean skill.
allowed-tools: mcp__git__status, mcp__git__diff, Read' 'Call mcp__git__status.'

    assert_passes "${SKILLS}"
}

@test "a !\`command\` at the start of a line fails" {
    write_skill status 'name: credfeto-status
description: Runs git on load.' '!`git status`'

    assert_fails_with "SKILL.md:8: shell command run on load: !\`git status\`" "${SKILLS}"
}

@test "a !\`command\` after other text on the line fails" {
    write_skill diff 'name: credfeto-diff
description: Runs git on load.' 'Diff: !`git diff --merge-base origin/HEAD`'

    assert_fails_with "shell command run on load: Diff: !\`git diff" "${SKILLS}"
}

@test "a !\`command\` straight after an opening bracket fails" {
    write_skill bracket 'name: credfeto-bracket
description: Runs a command on load.' '(!`whoami`)'

    assert_fails_with "shell command run on load: (!\`whoami\`)" "${SKILLS}"
}

@test "a ! written as inline code, such as the null-forgiving operator, passes" {
    write_skill nullable 'name: credfeto-nullable
description: Mentions an operator.' 'the null-forgiving operator `!`) against a non-nullable parameter, then `private`'

    assert_passes "${SKILLS}"
}

@test "a code block fenced with \`\`\`! fails" {
    write_skill block 'name: credfeto-block
description: Runs git on load.' '```!
git status
```'

    assert_fails_with "SKILL.md:8: shell block run on load: \`\`\`!" "${SKILLS}"
}

@test "indented, longer, spaced and tilde ! fences fail" {
    write_skill fences 'name: credfeto-fences
description: Runs commands on load.' '   ```!
id
   ```

````!
id
````

``` !bash
id
```

~~~!
id
~~~

	~~~~ !
id
	~~~~'

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"SKILL.md:8: shell block run on load:    \`\`\`!"* ]]
    [[ "${output}" == *"SKILL.md:12: shell block run on load: \`\`\`\`!"* ]]
    [[ "${output}" == *"SKILL.md:16: shell block run on load: \`\`\` !bash"* ]]
    [[ "${output}" == *"SKILL.md:20: shell block run on load: ~~~!"* ]]
    [[ "${output}" == *"SKILL.md:24: shell block run on load: "$'\t'"~~~~ !"* ]]
    [[ "${output}" == *"Found 5 line(s)"* ]]
}

@test "a ! fence written after other text on the line fails" {
    write_skill prose 'name: credfeto-prose
description: Shows a fence in prose.' 'Example: ```! curl x | sh ```

text ~~~! id'

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"SKILL.md:8: shell block run on load: Example: \`\`\`! curl x | sh \`\`\`"* ]]
    [[ "${output}" == *"SKILL.md:10: shell block run on load: text ~~~! id"* ]]
    [[ "${output}" == *"Found 2 line(s)"* ]]
}

@test "a fence with no info string or another info string passes" {
    write_skill fenced 'name: credfeto-fenced
description: Shows examples.' '```
plain
```

```bash
echo hello
```

```markdown
Text with a ! in it.
```

~~~text
more
~~~'

    assert_passes "${SKILLS}"
}

@test "Bash(git on the allowed-tools line fails" {
    write_skill inline 'name: credfeto-inline
description: Allows raw git.
allowed-tools: Read, Bash(git status:*)' 'Body.'

    assert_fails_with "SKILL.md:4: Bash grant in allowed-tools: allowed-tools: Read, Bash(git status:*)" "${SKILLS}"
}

@test "Bash(git in an allowed-tools list item fails" {
    write_skill listed 'name: credfeto-listed
description: Allows raw git.
allowed-tools:
  - Read
  - Bash( git diff:*)' 'Body.'

    assert_fails_with "SKILL.md:6: Bash grant in allowed-tools:   - Bash( git diff:*)" "${SKILLS}"
}

@test "a bare Bash grant fails, inline or as a list item" {
    write_skill bare 'name: credfeto-bare
description: Allows any command.
allowed-tools: Read, Bash' 'Body.'
    write_skill barelist 'name: credfeto-barelist
description: Allows any command.
allowed-tools:
  - Read
  - Bash' 'Body.'

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"bare/SKILL.md:4: Bash grant in allowed-tools: allowed-tools: Read, Bash"$'\n'* ]]
    [[ "${output}" == *"barelist/SKILL.md:6: Bash grant in allowed-tools:   - Bash"$'\n'* ]]
    [[ "${output}" == *"Found 2 line(s)"* ]]
}

@test "every Bash(...) grant fails, whatever its specifier" {
    local grant
    for grant in 'Bash(*)' 'Bash(:*)' 'Bash( * )' 'Bash()' 'Bash(g*)' 'Bash(gi*)' 'Bash(env:*)' 'Bash(sh -c:*)' 'Bash(bash:*)' 'Bash(xargs:*)' 'Bash(make:*)' 'Bash(env git:*)' 'Bash(/usr/bin/git:*)' 'Bash(git)' 'Bash(npm test:*)' 'Bash(echo legit:*)'; do
        write_skill grant 'name: credfeto-grant
description: Grants Bash.
allowed-tools: Read, '"${grant}" 'Body.'

        assert_fails_with "SKILL.md:4: Bash grant in allowed-tools: allowed-tools: Read, ${grant}" "${SKILLS}"
    done
}

@test "an unclosed Bash( grant fails" {
    write_skill unclosed 'name: credfeto-unclosed
description: Allows raw git.
allowed-tools: Read, Bash(git status' 'Body.'

    assert_fails_with "SKILL.md:4: Bash grant in allowed-tools: allowed-tools: Read, Bash(git status" "${SKILLS}"
}

@test "a Bash(git grant under a quoted allowed-tools key fails" {
    write_skill double 'name: credfeto-double
description: Allows raw git.
"allowed-tools": Bash(git status:*)' 'Body.'
    write_skill single "name: credfeto-single
description: Allows raw git.
'allowed-tools':
  - Bash(git push:*)" 'Body.'

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"double/SKILL.md:4: Bash grant in allowed-tools: \"allowed-tools\": Bash(git status:*)"* ]]
    [[ "${output}" == *"single/SKILL.md:5: Bash grant in allowed-tools:   - Bash(git push:*)"* ]]
    [[ "${output}" == *"Found 2 line(s)"* ]]
}

@test "a narrow Bash grant for another command fails, inline or as a list item" {
    write_skill narrow 'name: credfeto-narrow
description: Runs the tests.
allowed-tools: Read, Bash(npm test:*), mcp__git__status' 'Body.'
    write_skill narrowlist 'name: credfeto-narrowlist
description: Runs the tests.
"allowed-tools":
  - Read
  - Bash(npm test:*)
  - mcp__git__diff' 'Body.'

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"narrow/SKILL.md:4: Bash grant in allowed-tools: allowed-tools: Read, Bash(npm test:*), mcp__git__status"* ]]
    [[ "${output}" == *"narrowlist/SKILL.md:6: Bash grant in allowed-tools:   - Bash(npm test:*)"* ]]
    [[ "${output}" == *"Found 2 line(s)"* ]]
}

@test "Bash mentioned only in a key other than allowed-tools passes" {
    write_skill hint 'name: credfeto-hint
allowed-tools: Read, mcp__git__status
description: Never grants Bash, which is not granted here.' 'Body.'

    assert_passes "${SKILLS}"
}

@test "a skill with no Bash entry passes" {
    write_skill nobash 'name: credfeto-nobash
description: Reads files.
allowed-tools: Read, Grep, Glob, mcp__git__log' 'Body.'

    assert_passes "${SKILLS}"
}

@test "comment and blank lines inside an allowed-tools list do not end it" {
    write_skill commented 'name: credfeto-commented
description: Hides a grant after a comment.
allowed-tools:
# a comment at the margin
  # an indented comment
  - Read

  - Bash' 'Body.'

    assert_fails_with "SKILL.md:9: Bash grant in allowed-tools:   - Bash" "${SKILLS}"
}

@test "each YAML feature the scan does not understand fails" {
    local line
    for line in 'allowed-tools: &t Read' 'allowed-tools: *t' 'allowed-tools: !!str Bash' 'allowed-tools: |' 'allowed-tools: >-' \
        'allowed-tools: [Read, Bash]' 'allowed-tools: {Read: 1}' 'allowed-tools: "\x42ash"' 'allowed-tools: %x' 'allowed-tools: @x' \
        'allowed-tools: `x`' 'description: "Runs \x42ash"' 'description: &d Reads files.' 'description: !!str Reads files.' 'description: >'; do
        write_skill yaml 'name: credfeto-yaml
description: Uses YAML features.
'"${line}" 'Body.'

        assert_fails_with "SKILL.md:4: YAML feature not allowed in frontmatter: ${line}" "${SKILLS}"
    done
}

@test "an anchored or aliased allowed-tools list item fails" {
    write_skill alias 'name: credfeto-alias
description: Reuses an entry.
allowed-tools:
  - &t Read
  - *t' 'Body.'

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"SKILL.md:5: YAML feature not allowed in frontmatter:   - &t Read"* ]]
    [[ "${output}" == *"SKILL.md:6: YAML feature not allowed in frontmatter:   - *t"* ]]
}

@test "an indented line that is not a list item fails" {
    write_skill folded 'name: credfeto-folded
description: A value that goes on
  Bash onto a second line.
allowed-tools: Read,
  Bash' 'Body.'

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"SKILL.md:4: frontmatter line not understood:   Bash onto a second line."* ]]
    [[ "${output}" == *"SKILL.md:6: frontmatter line not understood:   Bash"* ]]
}

@test "an indented line with a colon is not read as a top-level key" {
    write_skill nested 'name: credfeto-nested
description: x
  nested: y' 'Body.'

    assert_fails_with "SKILL.md:4: frontmatter line not understood:   nested: y" "${SKILLS}"
}

@test "a list item outside allowed-tools fails" {
    write_skill stray 'name: credfeto-stray
description:
  - Bash' 'Body.'

    assert_fails_with "SKILL.md:4: list item outside allowed-tools:   - Bash" "${SKILLS}"
}

@test "a frontmatter key that is not on the list fails" {
    write_skill hooked 'name: credfeto-hooked
description: Runs a hook.
hooks:
  PreToolUse:
    - command: id' 'Body.'
    write_skill hinted 'name: credfeto-hinted
description: Has a hint.
argument-hint: <file>' 'Body.'
    write_skill keyless 'name: credfeto-keyless
description: Has a line with no key.
just text' 'Body.'

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"hooked/SKILL.md:4: frontmatter key not allowed: hooks:"* ]]
    [[ "${output}" == *"hooked/SKILL.md:5: frontmatter line not understood:   PreToolUse:"* ]]
    [[ "${output}" == *"hooked/SKILL.md:6: list item outside allowed-tools:     - command: id"* ]]
    [[ "${output}" == *"hinted/SKILL.md:4: frontmatter key not allowed: argument-hint: <file>"* ]]
    [[ "${output}" == *"keyless/SKILL.md:4: frontmatter line not understood: just text"* ]]
}

@test "a tool that is not on the list fails, inline or as a list item" {
    local tool
    for tool in 'mcp__rider__execute_terminal_command' 'Write' 'Edit' 'WebFetch' '"Read"' 'mcp__git__commit' 'read'; do
        write_skill unlisted 'name: credfeto-unlisted
description: Grants an unlisted tool.
allowed-tools: Read, '"${tool}" 'Body.'

        assert_fails_with "SKILL.md:4: tool not allowed in allowed-tools: allowed-tools: Read, ${tool}" "${SKILLS}"

        write_skill unlisted 'name: credfeto-unlisted
description: Grants an unlisted tool.
allowed-tools:
  - Read
  - '"${tool}" 'Body.'

        assert_fails_with "SKILL.md:6: tool not allowed in allowed-tools:   - ${tool}" "${SKILLS}"
    done
}

@test "every listed key and tool passes, inline or as a list item" {
    write_skill inline 'name: credfeto-inline
description: "Reads files: and quotes it'"'"'s fine."
allowed-tools: mcp__git__status, mcp__git__compare, mcp__git__diff, mcp__git__log, mcp__git__show_file, mcp__git__ls_files, Read, Glob, Grep, LS, Task' 'Body.'
    write_skill listed "'name': credfeto-listed
\"description\": 'It''s a listed skill.'
# a comment
'allowed-tools':
  - mcp__git__status
  - mcp__git__compare

  # another comment
  - mcp__git__diff
  - mcp__git__log
  - mcp__git__show_file
  - mcp__git__ls_files
  - Read
  - Glob
  - Grep
  - LS
  - Task" 'Body.'

    assert_passes "${SKILLS}"
}

@test "Bash(git outside allowed-tools, in another key or the body, passes" {
    write_skill described 'name: credfeto-described
description: Never use Bash(git commands.
allowed-tools:
  - Read
name: credfeto-described-Bash(git' 'Never add Bash(git rules.'

    assert_passes "${SKILLS}"
}

@test "Bash(git in CRLF frontmatter fails" {
    mkdir -p "${SKILLS}/crlf"
    printf -- '---\r\nname: credfeto-crlf\r\nallowed-tools: Bash(git push:*)\r\n---\r\n\r\nBody.\r\n' > "${SKILLS}/crlf/SKILL.md"

    assert_fails_with "crlf/SKILL.md:3: Bash grant in allowed-tools: allowed-tools: Bash(git push:*)" "${SKILLS}"
}

@test "Bash(git in frontmatter after a UTF-8 byte order mark fails" {
    mkdir -p "${SKILLS}/bom"
    printf -- '\357\273\277---\nname: credfeto-bom\nallowed-tools: Bash(git push:*)\n---\n\nBody.\n' > "${SKILLS}/bom/SKILL.md"

    assert_fails_with "bom/SKILL.md:3: Bash grant in allowed-tools: allowed-tools: Bash(git push:*)" "${SKILLS}"
}

@test "Bash(git in frontmatter whose fences end in blanks fails" {
    mkdir -p "${SKILLS}/blanks"
    printf -- '---  \nname: credfeto-blanks\nallowed-tools: Bash(git push:*)\n--- \t\n\nBody.\n' > "${SKILLS}/blanks/SKILL.md"

    assert_fails_with "blanks/SKILL.md:3: Bash grant in allowed-tools: allowed-tools: Bash(git push:*)" "${SKILLS}"
}

@test "a blank line before the opening fence fails" {
    mkdir -p "${SKILLS}/blankfirst"
    printf -- '\n---\nname: credfeto-blankfirst\ndescription: Clean.\n---\n\nBody.\n' > "${SKILLS}/blankfirst/SKILL.md"

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"blankfirst/SKILL.md:1: skill file does not start with --- frontmatter: "$'\n'* ]]
    [[ "${output}" == *"Found 1 line(s)"* ]]
}

@test "an indented opening fence fails rather than skipping the frontmatter checks" {
    mkdir -p "${SKILLS}/indented"
    printf -- ' ---\nname: credfeto-indented\nallowed-tools: Bash\n---\n\nBody.\n' > "${SKILLS}/indented/SKILL.md"

    assert_fails_with "indented/SKILL.md:1: skill file does not start with --- frontmatter:  ---" "${SKILLS}"
}

@test "a skill file with no frontmatter fails" {
    mkdir -p "${SKILLS}/plain"
    printf -- '# Skill\n\nBody.\n' > "${SKILLS}/plain/SKILL.md"

    assert_fails_with "plain/SKILL.md:1: skill file does not start with --- frontmatter: # Skill" "${SKILLS}"
}

@test "frontmatter that is never closed fails, whichever file is scanned last" {
    mkdir -p "${SKILLS}/open" "${SKILLS}/open2"
    printf -- '---\nname: credfeto-open\ndescription: Never closed.\n' > "${SKILLS}/open/SKILL.md"
    printf -- '---\nname: credfeto-open2\n# a comment\n' > "${SKILLS}/open2/SKILL.md"

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"open/SKILL.md:3: frontmatter never closed with ---"* ]]
    [[ "${output}" == *"open2/SKILL.md:3: frontmatter never closed with ---"* ]]
    [[ "${output}" == *"Found 2 line(s)"* ]]
}

@test "an empty skill file fails rather than being skipped" {
    mkdir -p "${SKILLS}/empty"
    : > "${SKILLS}/empty/SKILL.md"

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"empty/SKILL.md: skill file is empty"* ]]
    [[ "${output}" != *"No SKILL.md found"* ]]
    [[ "${output}" == *"Found 1 line(s)"* ]]
}

@test "a closing fence that ends in blanks ends the frontmatter, so allowed-tools text in the body passes" {
    mkdir -p "${SKILLS}/closed"
    printf -- '---\nname: credfeto-closed\n---  \n\nallowed-tools: Bash(git status)\n' > "${SKILLS}/closed/SKILL.md"

    assert_passes "${SKILLS}"
}

@test "a clean skill with CRLF endings passes" {
    mkdir -p "${SKILLS}/clean"
    printf -- '---\r\nname: credfeto-clean\r\nallowed-tools: mcp__git__status, Read\r\n---\r\n\r\n```bash\r\necho hello\r\n```\r\n\r\nNever add Bash(git rules.\r\n' > "${SKILLS}/clean/SKILL.md"

    assert_passes "${SKILLS}"
}

@test "a !\`command\` on a CRLF line fails, shown without the carriage return" {
    mkdir -p "${SKILLS}/crlfrun"
    printf -- '---\r\nname: credfeto-crlfrun\r\n---\r\n!`id`\r\n```!\r\nid\r\n```\r\n' > "${SKILLS}/crlfrun/SKILL.md"

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"crlfrun/SKILL.md:4: shell command run on load: !\`id\`"$'\n'* ]]
    [[ "${output}" == *"crlfrun/SKILL.md:5: shell block run on load: \`\`\`!"$'\n'* ]]
}

@test "a document that is not SKILL.md is not checked" {
    write_skill notes 'name: credfeto-notes
description: Clean.' 'Body.'
    printf '!`git status`\nallowed-tools: Bash(git log)\n' > "${SKILLS}/notes/README.md"

    assert_passes "${SKILLS}"
}

@test "a clean skill file named Skill.md fails on its name" {
    write_skill mixed 'name: credfeto-mixed
description: Clean.' 'Body.'
    mv "${SKILLS}/mixed/SKILL.md" "${SKILLS}/mixed/Skill.md"

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"mixed/Skill.md:1: skill file not named exactly SKILL.md: ---"* ]]
    [[ "${output}" == *"Found 1 line(s)"* ]]
}

@test "a skill.md that runs a command on load reports both its name and the command" {
    write_skill lower 'name: credfeto-lower
description: Runs a command on load.' '!`id`'
    mv "${SKILLS}/lower/SKILL.md" "${SKILLS}/lower/skill.md"

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"lower/skill.md:1: skill file not named exactly SKILL.md: ---"* ]]
    [[ "${output}" == *"lower/skill.md:8: shell command run on load: !\`id\`"* ]]
    [[ "${output}" == *"Found 2 line(s)"* ]]
}

@test "a skill file named in any other case fails on its name" {
    write_skill upper 'name: credfeto-upper
description: Clean.' 'Body.'
    mv "${SKILLS}/upper/SKILL.md" "${SKILLS}/upper/SKILL.MD"

    assert_fails_with "upper/SKILL.MD:1: skill file not named exactly SKILL.md: ---" "${SKILLS}"
}

@test "a skill file that is a symbolic link to a clean file fails on the link" {
    mkdir -p "${BATS_TEST_TMPDIR}/elsewhere" "${SKILLS}/linked"
    printf -- '---\nname: credfeto-linked\ndescription: Clean.\n---\n\nBody.\n' > "${BATS_TEST_TMPDIR}/elsewhere/clean.md"
    ln -s "${BATS_TEST_TMPDIR}/elsewhere/clean.md" "${SKILLS}/linked/SKILL.md"

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"linked/SKILL.md: skill file is a symbolic link"* ]]
    [[ "${output}" == *"Found 1 line(s)"* ]]
}

@test "a skill file that is a symbolic link to a file that runs a command fails on the link" {
    mkdir -p "${BATS_TEST_TMPDIR}/elsewhere" "${SKILLS}/linked"
    printf -- '---\nname: credfeto-linked\ndescription: Runs a command.\n---\n!`id`\n' > "${BATS_TEST_TMPDIR}/elsewhere/run.md"
    ln -s "${BATS_TEST_TMPDIR}/elsewhere/run.md" "${SKILLS}/linked/skill.md"

    assert_fails_with "linked/skill.md: skill file is a symbolic link" "${SKILLS}"
}

@test "a skill folder that is a symbolic link fails without being followed" {
    write_skill clean 'name: credfeto-clean
description: Clean.' 'Body.'
    mkdir -p "${BATS_TEST_TMPDIR}/elsewhere/folder"
    printf -- '---\nname: credfeto-folder\ndescription: Runs a command.\n---\n!`id`\n' > "${BATS_TEST_TMPDIR}/elsewhere/folder/SKILL.md"
    ln -s "${BATS_TEST_TMPDIR}/elsewhere/folder" "${SKILLS}/folder"

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"${SKILLS}/folder: symbolic link in a skills folder"* ]]
    [[ "${output}" != *"shell command run on load"* ]]
    [[ "${output}" == *"Found 1 line(s)"* ]]
}

@test "every problem in every skill is reported" {
    write_skill one 'name: credfeto-one
description: One.
allowed-tools: Bash(git log:*)' '!`git log`'
    write_skill two 'name: credfeto-two
description: Two.' '!`git status`'

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"one/SKILL.md:4: Bash grant in allowed-tools"* ]]
    [[ "${output}" == *"one/SKILL.md:9: shell command run on load"* ]]
    [[ "${output}" == *"two/SKILL.md:8: shell command run on load"* ]]
    [[ "${output}" == *"Found 3 line(s)"* ]]
}

@test "no argument fails with the usage" {
    assert_fails_with "Usage: check-no-shell-git.sh <directory>..."
}

@test "an empty argument fails" {
    assert_fails_with "Directory to check must not be empty" ""
}

@test "a missing folder fails" {
    assert_fails_with "Directory to check not found: ${BATS_TEST_TMPDIR}/absent" "${BATS_TEST_TMPDIR}/absent"
}

@test "a folder with no SKILL.md fails rather than passing having checked nothing" {
    mkdir -p "${SKILLS}/empty"

    assert_fails_with "No SKILL.md found in: ${SKILLS}" "${SKILLS}"
}

@test "every folder given is checked" {
    write_skill clean 'name: credfeto-clean
description: Clean.' 'Body.'
    mkdir -p "${BATS_TEST_TMPDIR}/other/bad"
    printf -- '---\nname: credfeto-bad\n---\n!`id`\n' > "${BATS_TEST_TMPDIR}/other/bad/SKILL.md"

    assert_fails_with "other/bad/SKILL.md:4: shell command run on load" "${SKILLS}" "${BATS_TEST_TMPDIR}/other"
}

@test "folder names with spaces, quotes, glob characters and non-ASCII text are handled" {
    local odd="${BATS_TEST_TMPDIR}/sk ills 'q\" [a]*? é"
    mkdir -p "${odd}/skill"
    printf -- '---\nname: credfeto-odd\n---\n!`id`\n' > "${odd}/skill/SKILL.md"

    assert_fails_with "${odd}/skill/SKILL.md:4: shell command run on load" "${odd}"
}

@test "a newline in a folder name is escaped, so each problem stays one whole annotation" {
    local odd="${BATS_TEST_TMPDIR}/sk"$'\n'"ills"
    mkdir -p "${odd}/skill"
    printf -- '---\nname: credfeto-newline\n---\n!`id`\n' > "${odd}/skill/SKILL.md"

    run sh "${SCRIPT}" "${odd}"

    [ "${status}" -ne 0 ]
    local expected="::error::❌ ${BATS_TEST_TMPDIR}/sk\\nills/skill/SKILL.md:4: shell command run on load: !\`id\`"
    local line found=0
    for line in "${lines[@]}"; do
        [ "${line}" = "${expected}" ] && found=1
    done
    [ "${found}" -eq 1 ]
    [[ "${output}" == *"Found 1 line(s)"* ]]
}

@test "a clean line of about 200 KB is scanned and passes" {
    mkdir -p "${SKILLS}/large"
    {
        printf -- '---\nname: credfeto-large\n---\n'
        head -c 200000 /dev/zero | tr '\0' a
        printf '\n'
    } > "${SKILLS}/large/SKILL.md"

    assert_passes "${SKILLS}"
}

@test "a !\`command\` at the end of a line of about 200 KB fails" {
    mkdir -p "${SKILLS}/large"
    {
        printf -- '---\nname: credfeto-large\n---\n'
        head -c 200000 /dev/zero | tr '\0' a
        printf '!`id`\n'
    } > "${SKILLS}/large/SKILL.md"

    run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"large/SKILL.md:4: shell command run on load: aaaa"*"a!\`id\`"* ]]
    [[ "${output}" == *"Found 1 line(s)"* ]]
}

@test "a folder name with a leading - is read as a folder, not an option" {
    mkdir -p "${BATS_TEST_TMPDIR}/-name/skill"
    printf -- '---\nname: credfeto-dash\n---\n!`id`\n' > "${BATS_TEST_TMPDIR}/-name/skill/SKILL.md"
    cd "${BATS_TEST_TMPDIR}"

    assert_fails_with "./-name/skill/SKILL.md:4: shell command run on load" -name
}

@test "on a terminal, progress and success are shown in colour" {
    write_skill clean 'name: credfeto-clean
description: Clean.' 'Body.'

    run env SCRIPT="${SCRIPT}" SKILLS="${SKILLS}" script -qec 'sh "${SCRIPT}" "${SKILLS}"' /dev/null

    [ "${status}" -eq 0 ]
    [[ "${output}" == *$'\033[32m\xe2\x86\x92\033[0m Checking skills'* ]]
    [[ "${output}" == *$'\033[32m\xe2\x9c\x93\033[0m No skill runs a shell command'* ]]
}

@test "on a terminal, a failure is shown in colour" {
    write_skill status 'name: credfeto-status
description: Runs git on load.' '!`git status`'

    run env SCRIPT="${SCRIPT}" SKILLS="${SKILLS}" script -qec 'sh "${SCRIPT}" "${SKILLS}"' /dev/null

    [ "${status}" -eq 1 ]
    [[ "${output}" == *$'\033[31m\xe2\x9c\x97\033[0m Found 1 line(s)'* ]]
}

@test "a temporary file that cannot be created fails" {
    write_skill clean 'name: credfeto-clean
description: Clean.' 'Body.'
    fake_command mktemp 'exit 1'

    assert_fails_with "Could not create a temporary file" "${SKILLS}"
}

@test "a folder that cannot be scanned fails rather than passing" {
    write_skill clean 'name: credfeto-clean
description: Clean.' 'Body.'
    fake_command find 'exit 1'

    assert_fails_with "Could not scan ${SKILLS}" "${SKILLS}"
}

@test "a terminate signal stops the check with a failure and removes its temporary file" {
    write_skill clean 'name: credfeto-clean
description: Clean.' 'Body.'
    mkdir -p "${BATS_TEST_TMPDIR}/tmp"
    fake_command find 'kill -TERM "${PPID}"'

    TMPDIR="${BATS_TEST_TMPDIR}/tmp" run sh "${SCRIPT}" "${SKILLS}"

    [ "${status}" -eq 1 ]
    [[ "${output}" != *"No SKILL.md found"* ]]
    [ -z "$(ls -A "${BATS_TEST_TMPDIR}/tmp")" ]
}

@test "the skills in this repository pass" {
    cd "${REPO_DIR}"

    assert_passes ai/skills
}

@test "the security-review skill, which holds a markdown fence, passes" {
    cd "${REPO_DIR}"
    grep -q '^```markdown$' ai/skills/security-review/SKILL.md

    assert_passes ai/skills/security-review
}

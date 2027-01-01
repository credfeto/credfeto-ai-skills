#!/usr/bin/env bats
# shellcheck shell=bash
# Covers the path checks in .github/actions/apply-reconcile-patch/action.yml, which reject a reconcile patch that
# changes a path outside the allowed set, a protected path, a .git segment or a CLAUDE.md or CLAUDE.local.md file.
# test/helpers/run-apply-reconcile-patch.js runs the action's inline script under node, with git stubbed so the
# patch appears to add each path given to it, and prints one line per core call the script makes.

bats_require_minimum_version 1.5.0

setup() {
    REPO_DIR="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
    ACTION="${REPO_DIR}/.github/actions/apply-reconcile-patch/action.yml"
    HARNESS="${REPO_DIR}/test/helpers/run-apply-reconcile-patch.js"
    export TMPDIR="${BATS_TEST_TMPDIR}"
    export ALLOWED_PATHS="ai/skills"
    export PROTECTED_PATHS="ai/skills/protected"
    export ALLOWED_DELETION_PARENT=""
}

# apply_patch <path>...: runs the action as if the patch added each path.
apply_patch() {
    run node "${HARNESS}" "${ACTION}" "$@"
    [ "${status}" -eq 0 ]
    [[ "${output}" != *"harness error:"* ]]
}

# assert_rejected <path> <reason>: the patch adding only <path> fails, reporting <reason> for it.
assert_rejected() {
    apply_patch "$1"
    [[ "${output}" == *"error: "*" A \"$1\" $2"* ]]
    [[ "${output}" == *"setFailed: "*" 1 change(s) in the patch are not allowed"* ]]
    [[ "${output}" != *"setOutput: has-changes="* ]]
}

@test "a CLAUDE.md file in a skill folder is rejected" {
    assert_rejected "ai/skills/x/CLAUDE.md" "has a CLAUDE.md or CLAUDE.local.md segment"
}

@test "a CLAUDE.local.md file in a skill folder is rejected" {
    assert_rejected "ai/skills/x/CLAUDE.local.md" "has a CLAUDE.md or CLAUDE.local.md segment"
}

@test "a CLAUDE.local.md file at the root is rejected as CLAUDE.local.md before the allowed paths are checked" {
    assert_rejected "CLAUDE.local.md" "has a CLAUDE.md or CLAUDE.local.md segment"
}

@test "a claude.md file in another case is rejected" {
    assert_rejected "ai/skills/x/claude.md" "has a CLAUDE.md or CLAUDE.local.md segment"
}

@test "a .gitattributes file is rejected for its .git segment" {
    assert_rejected ".gitattributes" "has a segment starting with .git"
}

@test "a file outside the allowed paths is rejected" {
    assert_rejected "docs/readme.md" "is outside the allowed paths"
}

@test "a file under a protected path is rejected" {
    assert_rejected "ai/skills/protected/SKILL.md" "is a protected path"
}

@test "a file whose name only starts with claude in a skill folder is accepted and applied" {
    apply_patch "ai/skills/x/claude-notes.md"
    [[ "${output}" != *"error: "* ]]
    [[ "${output}" != *"setFailed: "* ]]
    [[ "${output}" == *"info: "*" A \"ai/skills/x/claude-notes.md\""* ]]
    [[ "${output}" == *"setOutput: has-changes=true"* ]]
}

@test "a patch mixing an accepted and a rejected file reports only the rejected one" {
    apply_patch "ai/skills/x/claude-notes.md" "ai/skills/x/CLAUDE.md"
    [[ "${output}" == *"error: "*" A \"ai/skills/x/CLAUDE.md\" has a CLAUDE.md or CLAUDE.local.md segment"* ]]
    [[ "${output}" != *"claude-notes.md\" has "* ]]
    [[ "${output}" != *"claude-notes.md\" is "* ]]
    [[ "${output}" == *"setFailed: "*" 1 change(s) in the patch are not allowed"* ]]
    [[ "${output}" != *"setOutput: has-changes="* ]]
}

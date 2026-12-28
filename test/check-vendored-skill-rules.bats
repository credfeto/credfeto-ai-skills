#!/usr/bin/env bats
# shellcheck shell=bash
# Covers .github/scripts/check-vendored-skill-rules.sh, which fails when a
# pull request changes a vendored skill's ai/skills/<skill>/SKILL.md without
# changing its "### <skill>" section in
# ai/local/upstream-sources.instructions.md. Each case builds a temporary
# repository whose origin/main is the merge base, with git's global and system
# configuration and hooks turned off so the container's own settings do not
# apply.

bats_require_minimum_version 1.5.0

RULES="ai/local/upstream-sources.instructions.md"

setup() {
    REPO_DIR="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
    SCRIPT="${REPO_DIR}/.github/scripts/check-vendored-skill-rules.sh"
    export GIT_CONFIG_GLOBAL=/dev/null
    export GIT_CONFIG_SYSTEM=/dev/null
    unset RECONCILE_ONLY PR_AUTHOR

    WORK="${BATS_TEST_TMPDIR}/repo"
    git init -q "${WORK}"
    cd "${WORK}" || return 1
    git config user.name "Test"
    git config user.email "test@example.invalid"
    git config commit.gpgsign false
    git config core.hooksPath "${BATS_TEST_TMPDIR}/no-hooks"
    git checkout -q -b work

    write_rules "General rules." "Alpha rules." "Alpha notes." "Beta rules."
    write_skill alpha-skill "Alpha text."
    write_skill beta-skill "Beta text."
    write_skill local-skill "Local text."
    printf 'Readme.\n' > README.md
    commit_all "Base"
    git update-ref refs/remotes/origin/main HEAD
}

# write_rules <general> <alpha> <alpha notes> <beta>
write_rules() {
    mkdir -p ai/local
    printf '# Upstream Sources\n\n## Vendored Upstream Sources\n\n%s\n\n### alpha-skill\n\n%s\n\n#### Notes\n\n%s\n\n### beta-skill\n\n%s\n\n## Other\n\nOther text.\n' \
        "$1" "$2" "$3" "$4" > "${RULES}"
}

# write_skill <name> <body>
write_skill() {
    mkdir -p "ai/skills/$1"
    printf -- '---\nname: %s\n---\n\n%s\n' "$1" "$2" > "ai/skills/$1/SKILL.md"
}

commit_all() {
    git add -A
    git commit -q -m "$1"
}

assert_passes() {
    run sh "${SCRIPT}" "$@"
    [ "${status}" -eq 0 ]
    [[ "${output}" != *"::error"* ]]
}

assert_fails_with() {
    local expected="$1"
    shift
    run sh "${SCRIPT}" "$@"
    [ "${status}" -ne 0 ]
    [[ "${output}" == *"${expected}"* ]]
}

alpha_error="::error file=ai/skills/alpha-skill/SKILL.md::ai/skills/alpha-skill/SKILL.md changed but its '### alpha-skill' section in ${RULES} did not"

@test "a vendored skill changed without its section fails, naming the skill file" {
    write_skill alpha-skill "Alpha text, edited."
    commit_all "Edit alpha"

    assert_fails_with "${alpha_error}" main
    [[ "${output}" == *"A vendored skill changed without its section in ${RULES}"* ]]
}

@test "a vendored skill changed together with its section passes" {
    write_skill alpha-skill "Alpha text, edited."
    write_rules "General rules." "Alpha rules, edited." "Alpha notes." "Beta rules."
    commit_all "Edit alpha and its rules"

    assert_passes main
    [[ "${output}" == *"Every changed vendored skill has its section in ${RULES} changed too"* ]]
}

@test "a change under a #### sub-heading counts as a change to the skill's section" {
    write_skill alpha-skill "Alpha text, edited."
    write_rules "General rules." "Alpha rules." "Alpha notes, edited." "Beta rules."
    commit_all "Edit alpha and its notes"

    assert_passes main
}

@test "a change only to the general section does not count as a change to the skill's section" {
    write_skill alpha-skill "Alpha text, edited."
    write_rules "General rules, edited." "Alpha rules." "Alpha notes." "Beta rules."
    commit_all "Edit alpha and the general rules"

    assert_fails_with "${alpha_error}" main
}

@test "a change only to another skill's section does not count as a change to the skill's section" {
    write_skill alpha-skill "Alpha text, edited."
    write_rules "General rules." "Alpha rules." "Alpha notes." "Beta rules, edited."
    commit_all "Edit alpha and the beta rules"

    assert_fails_with "${alpha_error}" main
}

@test "every vendored skill changed without its section is reported" {
    write_skill alpha-skill "Alpha text, edited."
    write_skill beta-skill "Beta text, edited."
    commit_all "Edit alpha and beta"

    assert_fails_with "${alpha_error}" main
    [[ "${output}" == *"::error file=ai/skills/beta-skill/SKILL.md::"* ]]
}

@test "a change that touches no vendored skill passes" {
    printf 'Readme, edited.\n' > README.md
    write_skill local-skill "Local text, edited."
    commit_all "Edit unrelated files"

    assert_passes main
    [[ "${output}" == *"No vendored skill changed"* ]]
}

@test "a section change compares against the merge base, not the tip of origin/main" {
    git checkout -q -b mainline
    write_rules "General rules." "Alpha rules, changed on main." "Alpha notes." "Beta rules."
    commit_all "Edit the alpha rules on main"
    git update-ref refs/remotes/origin/main HEAD
    git checkout -q work
    write_skill alpha-skill "Alpha text, edited."
    commit_all "Edit alpha"

    assert_fails_with "${alpha_error}" main
}

@test "a newly vendored skill added with its section passes" {
    write_skill gamma-skill "Gamma text."
    printf '\n### gamma-skill\n\nGamma rules.\n' >> "${RULES}"
    commit_all "Vendor gamma"

    assert_passes main
    [[ "${output}" == *"ai/skills/gamma-skill/SKILL.md changed together with its '### gamma-skill' section"* ]]
}

@test "a skill whose section is removed in the same change passes" {
    write_skill beta-skill "Beta text, now maintained here."
    printf '# Upstream Sources\n\n## Vendored Upstream Sources\n\nGeneral rules.\n\n### alpha-skill\n\nAlpha rules.\n\n#### Notes\n\nAlpha notes.\n\n## Other\n\nOther text.\n' > "${RULES}"
    commit_all "Stop vendoring beta"

    assert_passes main
}

@test "the reconcile-only label exempts a vendored skill changed without its section" {
    write_skill alpha-skill "Alpha text, edited."
    commit_all "Edit alpha"

    RECONCILE_ONLY=true assert_passes main
    [[ "${output}" == *"Skipped: the pull request has the reconcile-only label"* ]]
}

@test "RECONCILE_ONLY set to false does not exempt the change" {
    write_skill alpha-skill "Alpha text, edited."
    commit_all "Edit alpha"

    RECONCILE_ONLY=false assert_fails_with "${alpha_error}" main
}

@test "a pull request from skills-reconciler[bot] is exempt" {
    write_skill alpha-skill "Alpha text, edited."
    commit_all "Edit alpha"

    PR_AUTHOR="skills-reconciler[bot]" assert_passes main
    [[ "${output}" == *"Skipped: the pull request was opened by skills-reconciler[bot]"* ]]
}

@test "a pull request from agents-reconciler[bot] is exempt" {
    write_skill alpha-skill "Alpha text, edited."
    commit_all "Edit alpha"

    PR_AUTHOR="agents-reconciler[bot]" assert_passes main
    [[ "${output}" == *"Skipped: the pull request was opened by agents-reconciler[bot]"* ]]
}

@test "a pull request from a user named like a reconcile bot without the [bot] suffix is not exempt" {
    write_skill alpha-skill "Alpha text, edited."
    commit_all "Edit alpha"

    PR_AUTHOR="skills-reconciler" assert_fails_with "${alpha_error}" main
}

@test "a pull request from a user whose name matches [bot] only as a bracket pattern is not exempt" {
    write_skill alpha-skill "Alpha text, edited."
    commit_all "Edit alpha"

    PR_AUTHOR="skills-reconcilerb" assert_fails_with "${alpha_error}" main
}

@test "a heading that is not a skill folder name fails" {
    printf '\n### not a skill\n\nText.\n' >> "${RULES}"
    commit_all "Add a bad heading"

    assert_fails_with "Heading '### not a skill' in ${RULES} is not a skill folder name" main
}

@test "a base ref with no origin branch fails" {
    assert_fails_with "Could not find the merge base of origin/missing and HEAD" missing
}

@test "no base ref fails with the usage" {
    assert_fails_with "Usage: check-vendored-skill-rules.sh <base-ref>"
}

@test "an empty base ref fails" {
    assert_fails_with "Base ref must not be empty" ""
}

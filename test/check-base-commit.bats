#!/usr/bin/env bats
# shellcheck shell=bash
# Covers .github/scripts/check-base-commit.sh: when a reconcile patch may be
# applied to a branch that has moved on since the patch was made.

bats_require_minimum_version 1.5.0

setup() {
    REPO_DIR="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
    SCRIPT="${REPO_DIR}/.github/scripts/check-base-commit.sh"
    ORIGIN="${BATS_TEST_TMPDIR}/origin"
    PATCHES="${BATS_TEST_TMPDIR}/patch"
    mkdir -p "${PATCHES}"

    export GIT_AUTHOR_NAME="test" GIT_AUTHOR_EMAIL="test@example.com"
    export GIT_COMMITTER_NAME="test" GIT_COMMITTER_EMAIL="test@example.com"
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    export GITHUB_REF_NAME="main"

    git init -q -b main "${ORIGIN}"
    mkdir -p "${ORIGIN}/ai/skills/alpha" "${ORIGIN}/ai/global"
    printf 'alpha\n' > "${ORIGIN}/ai/skills/alpha/SKILL.md"
    printf 'rules\n' > "${ORIGIN}/ai/global/npm.instructions.md"
    git -C "${ORIGIN}" add --all
    git -C "${ORIGIN}" commit -q -m "base"
    BASE="$(git -C "${ORIGIN}" rev-parse HEAD)"
}

# make_patch <file> <new-content>: the patch the agent would make from BASE
make_patch() {
    printf '%s\n' "$2" > "${ORIGIN}/$1"
    git -C "${ORIGIN}" diff --binary > "${PATCHES}/changes.patch"
    git -C "${ORIGIN}" checkout -q -- "$1"
}

# push_to_main <file> <content>: an unrelated or related commit landing on main
push_to_main() {
    printf '%s\n' "$2" > "${ORIGIN}/$1"
    git -C "${ORIGIN}" commit -q -a -m "change $1"
}

check() {
    cd "$1" || return 1
    run --separate-stderr sh "${SCRIPT}" "$2" "${PATCHES}"
    cd "${BATS_TEST_TMPDIR}" || return 1
}

@test "passes when the branch is still on the commit the patch was made from" {
    make_patch ai/skills/alpha/SKILL.md "alpha v2"
    check "${ORIGIN}" "${BASE}"
    [ "${status}" -eq 0 ]
    [[ "${output}" == *"main is at ${BASE}"* ]]
}

@test "passes when only files the patch does not change moved on" {
    make_patch ai/skills/alpha/SKILL.md "alpha v2"
    push_to_main ai/global/npm.instructions.md "rules v2"
    check "${ORIGIN}" "${BASE}"
    [ "${status}" -eq 0 ]
    [[ "${output}" == *"none of the files the patch changes did"* ]]
}

@test "fails when a file the patch changes moved on" {
    make_patch ai/skills/alpha/SKILL.md "alpha v2"
    push_to_main ai/skills/alpha/SKILL.md "alpha from a human"
    check "${ORIGIN}" "${BASE}"
    [ "${status}" -eq 1 ]
    [[ "${output}" == *"ai/skills/alpha/SKILL.md changed on main"* ]]
}

@test "fails when the branch no longer descends from the patch's commit" {
    make_patch ai/skills/alpha/SKILL.md "alpha v2"
    git -C "${ORIGIN}" checkout -q --orphan rewritten
    git -C "${ORIGIN}" commit -q -m "rewritten history"
    check "${ORIGIN}" "${BASE}"
    [ "${status}" -eq 1 ]
    [[ "${output}" == *"does not descend from ${BASE}"* ]]
}

@test "passes an empty patch when the branch moved on" {
    : > "${PATCHES}/changes.patch"
    push_to_main ai/skills/alpha/SKILL.md "alpha from a human"
    check "${ORIGIN}" "${BASE}"
    [ "${status}" -eq 0 ]
    [[ "${output}" == *"the patch is empty"* ]]
}

@test "fails when the patch does not apply to the new head" {
    make_patch ai/skills/alpha/SKILL.md "alpha v2"
    git -C "${ORIGIN}" rm -q ai/skills/alpha/SKILL.md
    git -C "${ORIGIN}" commit -q -m "remove alpha"
    git -C "${ORIGIN}" commit -q --allow-empty -m "later"
    # The removal is a change to the patch's own file, so it is caught before git apply.
    check "${ORIGIN}" "${BASE}"
    [ "${status}" -eq 1 ]
}

@test "fails when expected-head is empty or not a SHA" {
    make_patch ai/skills/alpha/SKILL.md "alpha v2"
    check "${ORIGIN}" ""
    [ "${status}" -eq 1 ]
    [[ "${output}" == *"expected-head is not set"* ]]
    check "${ORIGIN}" 'main;echo'
    [ "${status}" -eq 1 ]
    [[ "${output}" == *"not a commit SHA"* ]]
}

@test "fails when the patch folder does not hold exactly one file" {
    make_patch ai/skills/alpha/SKILL.md "alpha v2"
    : > "${PATCHES}/second.patch"
    push_to_main ai/global/npm.instructions.md "rules v2"
    check "${ORIGIN}" "${BASE}"
    [ "${status}" -eq 1 ]
    [[ "${output}" == *"exactly one regular file"* ]]
}

@test "deepens a shallow checkout to find the patch's commit" {
    make_patch ai/skills/alpha/SKILL.md "alpha v2"
    push_to_main ai/global/npm.instructions.md "rules v2"
    push_to_main ai/global/npm.instructions.md "rules v3"
    git clone -q --depth 1 --branch main "file://${ORIGIN}" "${BATS_TEST_TMPDIR}/shallow"
    check "${BATS_TEST_TMPDIR}/shallow" "${BASE}"
    [ "${status}" -eq 0 ]
    [[ "${output}" == *"none of the files the patch changes did"* ]]
}

#!/usr/bin/env bats
# shellcheck shell=bash
# shellcheck disable=SC2016 # the fixtures hold literal backticked paths, so single-quoted backticks are intended
# Covers .github/scripts/check-registry-upstream-sources.sh, which fails when
# the ai/upstream files a skill's registry row in
# ai/local/skills.instructions.md names differ from those its "### <skill>"
# section in ai/local/upstream-sources.instructions.md names. Each case writes
# both files into a temporary folder and runs the script from there.

bats_require_minimum_version 1.5.0

REGISTRY="ai/local/skills.instructions.md"
RULES="ai/local/upstream-sources.instructions.md"

POINTER='`ai/local/upstream-sources.instructions.md`'
FILE_A='`ai/upstream/owner-a/a.md`'
FILE_B='`ai/upstream/owner-b/b.md`'
FILE_C='`ai/upstream/owner-c/c.md`'

setup() {
    REPO_DIR="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
    SCRIPT="${REPO_DIR}/.github/scripts/check-registry-upstream-sources.sh"
    WORK="${BATS_TEST_TMPDIR}/repo"
    mkdir -p "${WORK}/ai/local"
    cd "${WORK}" || return 1

    write_registry "$(row alpha-skill "${POINTER}, ${FILE_A}, ${FILE_B}")"
    write_rules "$(alpha_section "- Base: ${FILE_A}.
- Extra: ${FILE_B}.")"
}

# row <skill> <sources column>
row() {
    printf '| [%s](../skills/%s/SKILL.md) | `credfeto-%s` | %s |' "$1" "$1" "$1" "$2"
}

# write_registry <row>...: writes a registry table holding a local skill's row and then each given row.
write_registry() {
    {
        printf '# Skills\n\n## Skill Registry\n\n| Skill | Installed as | Source instruction files |\n| --- | --- | --- |\n'
        row local-skill '`local.instructions.md`'
        printf '\n'
        printf '%s\n' "$@"
        printf '\n## Installation\n\nText naming `ai/upstream/owner-c/c.md`.\n'
    } > "${REGISTRY}"
}

# alpha_section <body>
alpha_section() {
    printf '### alpha-skill\n\nThe alpha skill adapts these files, which live under `ai/upstream/`:\n\n%s\n' "$1"
}

# write_rules <skill section>...: writes the rules file with each given skill section, followed by a "##" section that
# names another upstream file, which must not count towards the last skill's section.
write_rules() {
    {
        printf '# Vendored Upstream Sources Instructions\n\n## Vendored Upstream Sources\n\nThese rules apply to every skill that names a file under `ai/upstream/`.\n\n'
        printf '%s\n\n' "$@"
        printf '## Other\n\nOther text naming %s.\n' "${FILE_C}"
    } > "${RULES}"
}

assert_passes_with() {
    run sh "${SCRIPT}"
    [ "${status}" -eq 0 ]
    [[ "${output}" != *"::error"* ]]
    [[ "${output}" == *"$1"* ]]
}

assert_fails_with() {
    run sh "${SCRIPT}" "${@:2}"
    [ "${status}" -ne 0 ]
    [[ "${output}" == *"$1"* ]]
}

all_match="Every skill's ai/upstream sources in ${REGISTRY} match its section in ${RULES}"
mismatch="The skill registry in ${REGISTRY} does not match the ai/upstream files in ${RULES}"
differ_error="::error file=${REGISTRY}::The ai/upstream files in the alpha-skill row of ${REGISTRY} differ from those in its '### alpha-skill' section in ${RULES}"

@test "a row naming the same ai/upstream files as its section passes" {
    assert_passes_with "${all_match}"
    [[ "${output}" == *"The alpha-skill row names the same ai/upstream files as its '### alpha-skill' section"* ]]
}

@test "the same files in a different order, with one named twice, pass" {
    write_registry "$(row alpha-skill "${FILE_B}, ${POINTER}, ${FILE_A}, ${FILE_B}")"

    assert_passes_with "${all_match}"
}

@test "a row naming a different ai/upstream file fails, naming both differences" {
    write_registry "$(row alpha-skill "${POINTER}, ${FILE_A}, ${FILE_C}")"

    assert_fails_with "${differ_error}; only in the row: [ai/upstream/owner-c/c.md]; only in the section: [ai/upstream/owner-b/b.md]"
    [[ "${output}" == *"${mismatch}"* ]]
}

@test "a row that drops an ai/upstream file fails" {
    write_registry "$(row alpha-skill "${POINTER}, ${FILE_A}")"

    assert_fails_with "${differ_error}; only in the row: []; only in the section: [ai/upstream/owner-b/b.md]"
}

@test "a row that adds an ai/upstream file named only outside the skill's section fails" {
    write_registry "$(row alpha-skill "${POINTER}, ${FILE_A}, ${FILE_B}, ${FILE_C}")"

    assert_fails_with "${differ_error}; only in the row: [ai/upstream/owner-c/c.md]; only in the section: []"
}

@test "a row whose ai/upstream files are all gone fails against a section that still names them" {
    write_registry "$(row alpha-skill "${POINTER}")"

    assert_fails_with "${differ_error}; only in the row: []; only in the section: [ai/upstream/owner-a/a.md, ai/upstream/owner-b/b.md]"
}

@test "a row naming ai/upstream files with no section for the skill fails" {
    write_rules

    assert_fails_with "::error file=${REGISTRY}::The alpha-skill row in ${REGISTRY} names ai/upstream files (ai/upstream/owner-a/a.md, ai/upstream/owner-b/b.md) but ${RULES} has no '### alpha-skill' section"
    [[ "${output}" == *"${mismatch}"* ]]
}

@test "a section naming ai/upstream files with no registry row fails" {
    write_rules "$(alpha_section "- Base: ${FILE_A}.
- Extra: ${FILE_B}.")" "### beta-skill

- Base: ${FILE_A}."

    assert_fails_with "::error file=${REGISTRY}::The '### beta-skill' section in ${RULES} names ai/upstream files (ai/upstream/owner-a/a.md) but ${REGISTRY} has no beta-skill row"
}

@test "a row naming ai/upstream files without the pointer to their rules fails" {
    write_registry "$(row alpha-skill "${FILE_A}, ${FILE_B}")"

    assert_fails_with "::error file=${REGISTRY}::The alpha-skill row in ${REGISTRY} names ai/upstream files but not ai/local/upstream-sources.instructions.md, which holds their adaptation rules"
    [[ "${output}" != *"${differ_error}"* ]]
}

@test "a row with no ai/upstream source and no section passes" {
    write_registry "$(row alpha-skill '`alpha.instructions.md`')"
    write_rules

    assert_passes_with "No skill names an ai/upstream source"
}

@test "a file named under a #### sub-heading counts towards the skill's section" {
    write_rules "$(alpha_section "- Base: ${FILE_A}.

#### Notes

- Extra: ${FILE_B}.")"

    assert_passes_with "${all_match}"
}

@test "the files of every row for the same skill are combined" {
    write_registry "$(row alpha-skill "${POINTER}, ${FILE_A}")" "$(row alpha-skill "${FILE_B}")"

    assert_passes_with "${all_match}"
}

@test "files with CRLF line endings and trailing blanks pass" {
    sed 's/$/  \r/' "${REGISTRY}" > "${REGISTRY}.crlf"
    mv "${REGISTRY}.crlf" "${REGISTRY}"
    sed 's/$/ \r/' "${RULES}" > "${RULES}.crlf"
    mv "${RULES}.crlf" "${RULES}"

    assert_passes_with "${all_match}"
}

@test "a heading that is not a skill folder name fails" {
    write_rules "$(alpha_section "- Base: ${FILE_A}.
- Extra: ${FILE_B}.")" "### not a skill

Text."

    assert_fails_with "Skill name 'not a skill' in ${REGISTRY} or ${RULES} is not a skill folder name"
}

@test "a registry row whose link text is not a skill folder name fails" {
    write_registry "$(row alpha-skill "${POINTER}, ${FILE_A}, ${FILE_B}")" "$(row 'bad/name' '`x.md`')"

    assert_fails_with "Skill name 'bad/name' in ${REGISTRY} or ${RULES} is not a skill folder name"
}

@test "a missing registry file fails" {
    rm "${REGISTRY}"

    assert_fails_with "Could not find ${REGISTRY}"
}

@test "a missing rules file fails" {
    rm "${RULES}"

    assert_fails_with "Could not find ${RULES}"
}

@test "an argument fails with the usage" {
    assert_fails_with "Usage: check-registry-upstream-sources.sh" extra
}

@test "the repository's own registry and rules match" {
    cd "${REPO_DIR}" || return 1

    assert_passes_with "${all_match}"
    [[ "${output}" == *"The security-review row names the same ai/upstream files as its '### security-review' section"* ]]
}

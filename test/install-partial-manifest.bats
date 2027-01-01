#!/usr/bin/env bats
# shellcheck shell=bash
# Covers how ai/skills/install and ai/agents/install record what they installed
# when a run fails part-way, so a later run can still remove an item whose
# source folder has gone.
#
# Each test copies the installer into its own folder beside fake source items,
# because the installer takes its sources from its own folder, and installs into
# a fake HOME. A fake cp on PATH fails to copy any item named broken, so a run
# installs the items before it and then stops.

bats_require_minimum_version 1.5.0

setup() {
    REPO_DIR="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
    SOURCE_DIR="${BATS_TEST_TMPDIR}/source"
    FAKE_BIN="${BATS_TEST_TMPDIR}/bin"
    REAL_CP="$(type -P cp)"
    export REAL_CP
    mkdir -p "${SOURCE_DIR}" "${FAKE_BIN}" "${BATS_TEST_TMPDIR}/home"

    cat > "${FAKE_BIN}/cp" <<'EOF'
#!/bin/sh
for arg in "$@"; do
    case "${arg}" in
        */broken/*) exit 1 ;;
    esac
done
exec "${REAL_CP}" "$@"
EOF
    chmod +x "${FAKE_BIN}/cp"

    export HOME="${BATS_TEST_TMPDIR}/home"
    export PATH="${FAKE_BIN}:${PATH}"
}

# use_installer <skills|agents>: copies that installer into SOURCE_DIR and sets where it installs to.
use_installer() {
    KIND="$1"
    cp "${REPO_DIR}/ai/${KIND}/install" "${SOURCE_DIR}/install"
    TARGET_ROOT="${HOME}/.claude/${KIND}"
    MANIFEST="${TARGET_ROOT}/.credfeto-ai-skills-${KIND}"
}

# add_source <name>...: adds a source item for the current installer.
add_source() {
    local name
    for name in "$@"; do
        mkdir -p "${SOURCE_DIR}/${name}"
        if [ "${KIND}" = "skills" ]; then
            printf '%s\n' "${name}" > "${SOURCE_DIR}/${name}/SKILL.md"
        else
            printf '%s\n' "${name}" > "${SOURCE_DIR}/${name}/AGENT.md"
        fi
    done
}

remove_source() {
    rm -rf "${SOURCE_DIR:?}/$1"
}

installed_path() {
    if [ "${KIND}" = "skills" ]; then
        printf '%s\n' "${TARGET_ROOT}/credfeto-$1"
    else
        printf '%s\n' "${TARGET_ROOT}/credfeto-$1.md"
    fi
}

# seed_previous_install <name>...: leaves the given items installed and recorded, as an earlier run would.
seed_previous_install() {
    local name
    mkdir -p "${TARGET_ROOT}"
    : > "${MANIFEST}"
    for name in "$@"; do
        if [ "${KIND}" = "skills" ]; then
            mkdir -p "$(installed_path "${name}")"
        else
            : > "$(installed_path "${name}")"
        fi
        printf '%s\n' "${name}" >> "${MANIFEST}"
    done
}

recorded_names() {
    sort "${MANIFEST}" | tr '\n' ' '
}

assert_failed_run_records_what_it_installed_and_the_previous_record() {
    use_installer "$1"
    seed_previous_install old
    add_source alpha broken

    run "${SOURCE_DIR}/install"

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"could not copy broken"* ]]
    [ -e "$(installed_path alpha)" ]
    [ "$(recorded_names)" = "alpha old " ]
    [ ! -e "${MANIFEST}.new" ]
}

assert_later_run_removes_what_a_failed_run_installed() {
    use_installer "$1"
    add_source alpha broken
    run "${SOURCE_DIR}/install"
    [ "${status}" -ne 0 ]
    [ -e "$(installed_path alpha)" ]

    remove_source alpha
    remove_source broken
    add_source charlie
    run "${SOURCE_DIR}/install"

    [ "${status}" -eq 0 ]
    [ ! -e "$(installed_path alpha)" ]
    [ -e "$(installed_path charlie)" ]
    [ "$(recorded_names)" = "charlie " ]
}

assert_failure_before_any_install_leaves_the_record_untouched() {
    use_installer "$1"
    seed_previous_install old
    # A trailing blank line would be dropped by any rewrite, so it shows the file was never written.
    printf '\n' >> "${MANIFEST}"
    cp "${MANIFEST}" "${BATS_TEST_TMPDIR}/expected"
    add_source broken

    run "${SOURCE_DIR}/install"

    [ "${status}" -ne 0 ]
    cmp "${BATS_TEST_TMPDIR}/expected" "${MANIFEST}"
}

assert_complete_run_drops_the_stale_items_it_removed() {
    use_installer "$1"
    seed_previous_install old
    add_source alpha

    run "${SOURCE_DIR}/install"

    [ "${status}" -eq 0 ]
    [ ! -e "$(installed_path old)" ]
    [ "$(recorded_names)" = "alpha " ]
    [ ! -e "${MANIFEST}.new" ]
}

@test "ai/skills/install records the skills a failed run installed beside the previous record" {
    assert_failed_run_records_what_it_installed_and_the_previous_record skills
}

@test "ai/agents/install records the agents a failed run installed beside the previous record" {
    assert_failed_run_records_what_it_installed_and_the_previous_record agents
}

@test "ai/skills/install removes a skill a failed run installed once its source has gone" {
    assert_later_run_removes_what_a_failed_run_installed skills
}

@test "ai/agents/install removes an agent a failed run installed once its source has gone" {
    assert_later_run_removes_what_a_failed_run_installed agents
}

@test "ai/skills/install leaves the record untouched when it fails before installing anything" {
    assert_failure_before_any_install_leaves_the_record_untouched skills
}

@test "ai/agents/install leaves the record untouched when it fails before installing anything" {
    assert_failure_before_any_install_leaves_the_record_untouched agents
}

@test "ai/skills/install keeps no removed stale skill in the record after a complete run" {
    assert_complete_run_drops_the_stale_items_it_removed skills
}

@test "ai/agents/install keeps no removed stale agent in the record after a complete run" {
    assert_complete_run_drops_the_stale_items_it_removed agents
}

#!/usr/bin/env bats
# shellcheck shell=bash
# Covers how ai/skills/install and ai/agents/install tell a refused sudo call
# apart from a missing path when --system checks what is already installed.
#
# Never runs real sudo and never touches /etc: sudo and id are fakes on PATH.
# The fake sudo runs each command itself, with any /etc/claude-code path moved
# under FAKE_ROOT, and refuses the commands named in FAKE_SUDO_REFUSE. When
# FAKE_SUDO_TRIGGER is set it refuses them only after a call matching that
# pattern, so a test can make sudo stop working part-way through a run.

bats_require_minimum_version 1.5.0

setup() {
    REPO_DIR="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
    SOURCE_DIR="${BATS_TEST_TMPDIR}/source"
    FAKE_BIN="${BATS_TEST_TMPDIR}/bin"
    FAKE_ROOT="${BATS_TEST_TMPDIR}/root"
    FAKE_SUDO_LOG="${BATS_TEST_TMPDIR}/sudo.log"
    FAKE_SUDO_TRIGGERED="${BATS_TEST_TMPDIR}/sudo.triggered"
    FAKE_SUDO_REFUSE=""
    FAKE_SUDO_TRIGGER=""
    export FAKE_ROOT FAKE_SUDO_LOG FAKE_SUDO_TRIGGERED FAKE_SUDO_REFUSE FAKE_SUDO_TRIGGER
    mkdir -p "${SOURCE_DIR}" "${FAKE_BIN}" "${FAKE_ROOT}" "${BATS_TEST_TMPDIR}/home"

    cat > "${FAKE_BIN}/sudo" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "${FAKE_SUDO_LOG}"
if [ -z "${FAKE_SUDO_TRIGGER}" ] || [ -e "${FAKE_SUDO_TRIGGERED}" ]; then
    case " ${FAKE_SUDO_REFUSE} " in
        *" $1 "*) exit 1 ;;
    esac
fi
if [ -n "${FAKE_SUDO_TRIGGER}" ]; then
    # shellcheck disable=SC2254
    case "$*" in
        ${FAKE_SUDO_TRIGGER}) : > "${FAKE_SUDO_TRIGGERED}" ;;
    esac
fi
remaining=$#
while [ "${remaining}" -gt 0 ]; do
    arg="$1"
    shift
    case "${arg}" in
        /etc/claude-code*) arg="${FAKE_ROOT}${arg}" ;;
    esac
    set -- "$@" "${arg}"
    remaining=$((remaining - 1))
done
exec "$@"
EOF
    chmod +x "${FAKE_BIN}/sudo"

    # sudo is only used for a non-root caller, so the test must not depend on who runs it.
    cat > "${FAKE_BIN}/id" <<'EOF'
#!/bin/sh
echo 1000
EOF
    chmod +x "${FAKE_BIN}/id"

    export HOME="${BATS_TEST_TMPDIR}/home"
    export PATH="${FAKE_BIN}:${PATH}"
}

# use_installer <skills|agents>: copies that installer into SOURCE_DIR and sets where it installs to.
use_installer() {
    KIND="$1"
    cp "${REPO_DIR}/ai/${KIND}/install" "${SOURCE_DIR}/install"
    TARGET_ROOT="${FAKE_ROOT}/etc/claude-code/.claude/${KIND}"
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

installed_path() {
    if [ "${KIND}" = "skills" ]; then
        printf '%s\n' "${TARGET_ROOT}/credfeto-$1"
    else
        printf '%s\n' "${TARGET_ROOT}/credfeto-$1.md"
    fi
}

# seed_previous_install <name>...: leaves the given items installed and recorded, as an earlier run would.
# Each installed skill holds a file named previous, so a test can see whether that copy survived.
seed_previous_install() {
    local name
    mkdir -p "${TARGET_ROOT}"
    : > "${MANIFEST}"
    for name in "$@"; do
        if [ "${KIND}" = "skills" ]; then
            mkdir -p "$(installed_path "${name}")"
            : > "$(installed_path "${name}")/previous"
        else
            : > "$(installed_path "${name}")"
        fi
        printf '%s\n' "${name}" >> "${MANIFEST}"
    done
}

recorded_names() {
    sort "${MANIFEST}" | tr '\n' ' '
}

assert_refused_sudo_is_not_read_as_a_missing_manifest() {
    use_installer "$1"
    seed_previous_install old
    cp "${MANIFEST}" "${BATS_TEST_TMPDIR}/expected"
    add_source alpha
    FAKE_SUDO_REFUSE="true test cat"

    run "${SOURCE_DIR}/install" --system

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"sudo could not run commands, so ${MANIFEST#"${FAKE_ROOT}"} could not be checked"* ]]
    [ ! -e "$(installed_path alpha)" ]
    [ -e "$(installed_path old)" ]
    cmp "${BATS_TEST_TMPDIR}/expected" "${MANIFEST}"
}

assert_missing_manifest_is_a_first_install() {
    use_installer "$1"
    add_source alpha

    run "${SOURCE_DIR}/install" --system

    [ "${status}" -eq 0 ]
    [ -e "$(installed_path alpha)" ]
    [ "$(recorded_names)" = "alpha " ]
}

assert_previous_manifest_removes_a_stale_item() {
    use_installer "$1"
    seed_previous_install old
    add_source alpha

    run "${SOURCE_DIR}/install" --system

    [ "${status}" -eq 0 ]
    [ ! -e "$(installed_path old)" ]
    [ -e "$(installed_path alpha)" ]
    [ "$(recorded_names)" = "alpha " ]
}

@test "ai/skills/install --system stops when sudo refuses to check for the previous manifest" {
    assert_refused_sudo_is_not_read_as_a_missing_manifest skills
}

@test "ai/agents/install --system stops when sudo refuses to check for the previous manifest" {
    assert_refused_sudo_is_not_read_as_a_missing_manifest agents
}

@test "ai/skills/install --system treats a genuinely missing manifest as a first install" {
    assert_missing_manifest_is_a_first_install skills
}

@test "ai/agents/install --system treats a genuinely missing manifest as a first install" {
    assert_missing_manifest_is_a_first_install agents
}

@test "ai/skills/install --system removes a stale skill listed in the previous manifest" {
    assert_previous_manifest_removes_a_stale_item skills
}

@test "ai/agents/install --system removes a stale agent listed in the previous manifest" {
    assert_previous_manifest_removes_a_stale_item agents
}

@test "ai/skills/install --system replaces an existing skill rather than nesting the new copy inside it" {
    use_installer skills
    seed_previous_install alpha
    add_source alpha

    run "${SOURCE_DIR}/install" --system

    [ "${status}" -eq 0 ]
    [ -f "$(installed_path alpha)/SKILL.md" ]
    [ ! -e "$(installed_path alpha)/previous" ]
    [ ! -e "$(installed_path alpha)/new" ]
}

@test "ai/skills/install --system stops when sudo refuses to check for an existing skill" {
    use_installer skills
    seed_previous_install alpha
    add_source alpha
    FAKE_SUDO_TRIGGER="mktemp -d *"
    FAKE_SUDO_REFUSE="true test"

    run "${SOURCE_DIR}/install" --system

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"sudo could not run commands, so /etc/claude-code/.claude/skills/credfeto-alpha could not be checked"* ]]
    [ -e "$(installed_path alpha)/previous" ]
    [ ! -e "$(installed_path alpha)/new" ]
}

@test "ai/skills/install --system keeps the moved-aside skill when sudo stops working before it is put back" {
    use_installer skills
    seed_previous_install alpha
    add_source alpha
    # rm still works, so a restore that read the refusal as a missing copy would delete the staging folder.
    FAKE_SUDO_TRIGGER="mv * */old"
    FAKE_SUDO_REFUSE="true test mv"

    run "${SOURCE_DIR}/install" --system

    [ "${status}" -ne 0 ]
    [[ "${output}" == *"could not move alpha into"* ]]
    local kept
    kept=$(find "${TARGET_ROOT}" -path '*/.credfeto-alpha.*/old/previous')
    [ -n "${kept}" ]
    [[ "${output}" == *"could not restore or remove the staging folder"* ]]
}

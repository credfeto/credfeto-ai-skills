#!/usr/bin/env bats
# shellcheck shell=bash
# Covers .github/scripts/extract-agent-response.sh: which of a reconcile
# agent's messages is taken as its response, and the result event it keeps.

bats_require_minimum_version 1.5.0

setup() {
    REPO_DIR="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
    SCRIPT="${REPO_DIR}/.github/scripts/extract-agent-response.sh"
    STREAM="${BATS_TEST_TMPDIR}/stream.jsonl"
    RESULT="${BATS_TEST_TMPDIR}/result.json"
    RESPONSE="${BATS_TEST_TMPDIR}/response.txt"
}

# assistant <message-id> <text> [parent-tool-use-id]
assistant() {
    jq -n -c --arg id "$1" --arg text "$2" --arg parent "${3:-}" \
        '{type: "assistant", message: {id: $id, content: [{type: "text", text: $text}]},
          parent_tool_use_id: (if $parent == "" then null else $parent end)}'
}

# result <text>
result() {
    jq -n -c --arg text "$1" \
        '{type: "result", result: $text, permission_denials: [{tool_name: "Bash", tool_input: {command: "ls"}}]}'
}

@test "takes the block from an earlier message when the final one lacks it" {
    {
        echo '{"type":"system","subtype":"init"}'
        assistant m1 "Starting the batches."
        assistant m2 "$(printf 'Summary.\nRECONCILED-BEGIN\nalpha\nbeta\nRECONCILED-END')"
        assistant m3 "Batch 6 had already reported, so there is nothing left to wait for."
        result "Batch 6 had already reported, so there is nothing left to wait for."
    } > "${STREAM}"

    run sh "${SCRIPT}" "${STREAM}" "${RESULT}" "${RESPONSE}"
    [ "${status}" -eq 0 ]
    grep -qx 'RECONCILED-BEGIN' "${RESPONSE}"
    grep -qx 'beta' "${RESPONSE}"
    run ! grep -q 'nothing left to wait for' "${RESPONSE}"
    [ "$(jq -r '.permission_denials[0].tool_name' "${RESULT}")" = "Bash" ]
}

@test "takes the last block when the agent wrote more than one response with it" {
    {
        assistant m1 "$(printf 'RECONCILED-BEGIN\nold\nRECONCILED-END')"
        assistant m2 "$(printf 'RECONCILED-BEGIN\nnew\nRECONCILED-END')"
        result "$(printf 'RECONCILED-BEGIN\nnew\nRECONCILED-END')"
    } > "${STREAM}"

    run sh "${SCRIPT}" "${STREAM}" "${RESULT}" "${RESPONSE}"
    [ "${status}" -eq 0 ]
    grep -qx 'new' "${RESPONSE}"
    run ! grep -qx 'old' "${RESPONSE}"
}

@test "ignores a block written by a sub-agent" {
    {
        assistant s1 "$(printf 'RECONCILED-BEGIN\nbatch-only\nRECONCILED-END')" toolu_1
        assistant m1 "I could not compare every skill."
        result "I could not compare every skill."
    } > "${STREAM}"

    run sh "${SCRIPT}" "${STREAM}" "${RESULT}" "${RESPONSE}"
    [ "${status}" -eq 0 ]
    run ! grep -q 'RECONCILED-BEGIN' "${RESPONSE}"
    grep -q 'could not compare' "${RESPONSE}"
}

@test "joins the text blocks of one message split across events" {
    {
        assistant m1 "$(printf 'RECONCILED-BEGIN\nalpha')"
        assistant m1 "$(printf 'beta\nRECONCILED-END')"
        result "done"
    } > "${STREAM}"

    run sh "${SCRIPT}" "${STREAM}" "${RESULT}" "${RESPONSE}"
    [ "${status}" -eq 0 ]
    grep -qx 'alpha' "${RESPONSE}"
    grep -qx 'RECONCILED-END' "${RESPONSE}"
}

@test "falls back to the final result when no message has the block" {
    {
        assistant m1 "Working."
        result "Stopped on a denied command."
    } > "${STREAM}"

    run sh "${SCRIPT}" "${STREAM}" "${RESULT}" "${RESPONSE}"
    [ "${status}" -eq 0 ]
    [ "$(cat "${RESPONSE}")" = "Stopped on a denied command." ]
}

@test "writes empty files for an empty or non-JSON stream" {
    printf 'not json\n' > "${STREAM}"

    run sh "${SCRIPT}" "${STREAM}" "${RESULT}" "${RESPONSE}"
    [ "${status}" -eq 0 ]
    [ ! -s "${RESULT}" ]
    [ ! -s "${RESPONSE}" ]
}

@test "fails with usage when given the wrong number of arguments" {
    run sh "${SCRIPT}" "${STREAM}"
    [ "${status}" -eq 2 ]
    [[ "${output}" == *Usage* ]]
}

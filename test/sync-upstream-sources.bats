#!/usr/bin/env bats
# shellcheck shell=bash
# shellcheck disable=SC2016 # the backticks in the manifest text are literal characters, not command substitution
# Covers .github/scripts/sync-upstream-sources.sh, which mirrors the files that
# an upstream sources manifest lists into a folder. A fake git on PATH serves
# each upstream repository from a fixture folder, so no case uses the network;
# the last case checks that the manifest in this repository describes exactly
# the files vendored in ai/upstream.

bats_require_minimum_version 1.5.0

ONE=1111111111111111111111111111111111111111
TWO=2222222222222222222222222222222222222222

setup() {
    REPO_DIR="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
    SCRIPT="${REPO_DIR}/.github/scripts/sync-upstream-sources.sh"
    DEST="${BATS_TEST_TMPDIR}/upstream"
    MANIFEST="${DEST}/sources.md"
    export FAKE_UPSTREAM="${BATS_TEST_TMPDIR}/remote"
    export FAKE_GIT_LOG="${BATS_TEST_TMPDIR}/git.log"
    mkdir -p "${DEST}" "${FAKE_UPSTREAM}" "${BATS_TEST_TMPDIR}/bin"
    : >"${FAKE_GIT_LOG}"
    write_fake_git
    PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
}

# write_fake_git: puts a git on PATH that serves https://github.com/<owner>/<repo>.git at <sha>
# from ${FAKE_UPSTREAM}/<owner>/<repo>/<sha>/ and logs every call to ${FAKE_GIT_LOG}.
write_fake_git() {
    cat >"${BATS_TEST_TMPDIR}/bin/git" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"${FAKE_GIT_LOG}"
case " $* " in
    *" ${FAKE_GIT_FAIL:-no-such-command} "*) echo "fatal: failing ${FAKE_GIT_FAIL} as asked" >&2; exit 1 ;;
esac
dir=.
while [ "$#" -gt 0 ]; do
    case "$1" in
        -C) dir=$2; shift 2 ;;
        -c) shift 2 ;;
        *) break ;;
    esac
done
command=$1
shift
case "${command}" in
    init)
        for last in "$@"; do :; done
        mkdir -p "${last}/.git" ;;
    remote)
        printf '%s\n' "$3" >"${dir}/.git/url" ;;
    fetch)
        for commit in "$@"; do :; done
        url=$(cat "${dir}/.git/url")
        repository=${url#https://github.com/}
        repository=${repository%.git}
        source="${FAKE_UPSTREAM}/${repository}/${commit}"
        [ -d "${source}" ] || { echo "fatal: remote error: not our ref ${commit}" >&2; exit 128; }
        printf '%s\n' "${source}" >"${dir}/.git/FETCH_HEAD" ;;
    checkout)
        source=$(cat "${dir}/.git/FETCH_HEAD")
        while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do shift; done
        shift
        for path in "$@"; do
            [ -e "${source}/${path}" ] || [ -L "${source}/${path}" ] || { echo "error: pathspec '${path}' did not match" >&2; exit 1; }
            mkdir -p "${dir}/$(dirname "${path}")"
            cp -RP "${source}/${path}" "${dir}/${path}"
        done ;;
    *)
        echo "fake git: unexpected command ${command}" >&2
        exit 2 ;;
esac
EOF
    chmod +x "${BATS_TEST_TMPDIR}/bin/git"
}

# fail_command <name> <text>: puts a <name> on PATH ahead of the real one that fails when its arguments contain <text>
# and otherwise runs the real command.
fail_command() {
    local real
    real="$(command -v "$1")"
    printf '#!/bin/sh\ncase "$*" in\n    *%s*) echo "%s: failing as asked" >&2; exit 1 ;;\nesac\nexec %s "$@"\n' \
        "'$2'" "$1" "'${real}'" >"${BATS_TEST_TMPDIR}/bin/$1"
    chmod +x "${BATS_TEST_TMPDIR}/bin/$1"
}

# skip_as_root: permission tests cannot fail for root, which ignores file modes.
skip_as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        skip "root ignores file permissions"
    fi
}

# upstream_file <owner/repo> <commit> <path> <content>: adds a file to a fake upstream repository.
upstream_file() {
    mkdir -p "$(dirname "${FAKE_UPSTREAM}/$1/$2/$3")"
    printf '%s' "$4" >"${FAKE_UPSTREAM}/$1/$2/$3"
}

# write_manifest_to <file> <row>...: writes a manifest whose table holds the given rows.
write_manifest_to() {
    local file="$1"
    shift
    {
        printf '# Upstream Sources\n\nSome prose.\n\n'
        printf '| Repository | Commit | Path | Destination | Licence |\n'
        printf '| --- | --- | --- | --- | --- |\n'
        printf '%s\n' "$@"
        printf '\nMore prose.\n'
    } >"${file}"
}

# write_manifest <row>...: writes the default manifest, ${MANIFEST}.
write_manifest() {
    write_manifest_to "${MANIFEST}" "$@"
}

# row <owner/repo> <commit> <path> <destination> [licence]
row() {
    printf '| `%s` | `%s` | `%s` | `%s` | %s |' "$1" "$2" "$3" "$4" "${5:-MIT}"
}

assert_fails_with() {
    local expected="$1"
    shift
    run sh "${SCRIPT}" "$@"
    [ "${status}" -ne 0 ]
    [[ "${output}" == *"${expected}"* ]]
}

# one_file_manifest [destination]: serves a.md (holding 'a') from owner/repo at ${ONE} and writes ${MANIFEST} with
# the one row that copies it to [destination], a.md by default.
one_file_manifest() {
    upstream_file owner/repo "${ONE}" a.md 'a'
    write_manifest "$(row owner/repo "${ONE}" a.md "${1:-a.md}")"
}

# assert_fails_unchanged <expected>: syncing ${MANIFEST} into ${DEST} fails with <expected> and leaves a file already
# in the destination unchanged.
assert_fails_unchanged() {
    printf 'old' >"${DEST}/keep.md"
    assert_fails_with "$1" "${MANIFEST}" "${DEST}"
    [ "$(cat "${DEST}/keep.md")" = "old" ]
}

# assert_row_fails_with <expected> <row>...: the manifest with these rows is refused and nothing is fetched or changed.
assert_row_fails_with() {
    local expected="$1"
    shift
    write_manifest "$@"
    mkdir -p "${DEST}/existing-folder"
    printf 'keep' >"${DEST}/existing-folder/file"

    assert_fails_with "${expected}" "${MANIFEST}" "${DEST}"
    [ ! -s "${FAKE_GIT_LOG}" ]
    [ "$(cat "${DEST}/existing-folder/file")" = "keep" ]
}

# assert_normalised <upstream bytes> <expected bytes>: syncing a file holding the first printf format gives the second.
# shellcheck disable=SC2059 # the arguments are printf formats on purpose, so each case can spell out its escapes
assert_normalised() {
    mkdir -p "${FAKE_UPSTREAM}/owner/repo/${ONE}"
    printf -- "$1" >"${FAKE_UPSTREAM}/owner/repo/${ONE}/file.md"
    printf -- "$2" >"${BATS_TEST_TMPDIR}/expected"
    write_manifest "$(row owner/repo "${ONE}" file.md file.md)"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    cmp "${BATS_TEST_TMPDIR}/expected" "${DEST}/owner-repo/file.md"
}

# fail_git_on <command>: makes the fake git fail when its arguments include <command>.
# Set through a helper defined before the first @test, so no test assigns the variable itself.
fail_git_on() {
    export FAKE_GIT_FAIL="$1"
}

@test "a listed file is copied to its destination inside the repository's folder" {
    upstream_file owner/repo "${ONE}" .claude/commands/review.md 'review text'
    write_manifest "$(row owner/repo "${ONE}" .claude/commands/review.md commands/review.md)"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    [ "$(cat "${DEST}/owner-repo/commands/review.md")" = "review text" ]
    [ ! -e "${DEST}/owner-repo/.claude" ]
    [[ "${output}" == *"Synced 1 file(s) from 1 upstream source(s)"* ]]
}

@test "a clean file is copied unchanged, keeping non-ASCII text, inner blank lines and leading whitespace" {
    assert_normalised '\n---\n  indented\n\n\ncaf\303\251 \342\200\231 \342\206\222 end\n' '\n---\n  indented\n\n\ncaf\303\251 \342\200\231 \342\206\222 end\n'
}

@test "em dashes and en dashes become plain hyphens, keeping the text around them" {
    assert_normalised 'a \342\200\224 b\n1\342\200\2233\n\342\200\224\342\200\223\n' 'a - b\n1-3\n--\n'
}

@test "a dash at a line end becomes a hyphen and trailing whitespace after it is still stripped" {
    assert_normalised 'end \342\200\224  \r\nnext \342\200\223\n' 'end -\nnext -\n'
}

@test "other characters that share the dashes' leading bytes pass through unchanged" {
    assert_normalised '\342\200\222 \342\200\225 \342\200\230\n' '\342\200\222 \342\200\225 \342\200\230\n'
}

@test "trailing spaces and tabs are stripped from every line, and whitespace-only lines become empty" {
    assert_normalised 'a  \nb\t\n> \n \t \nc\n' 'a\nb\n>\n\nc\n'
}

@test "a missing final newline is added" {
    assert_normalised 'a\nlast line' 'a\nlast line\n'
}

@test "trailing blank and whitespace-only lines are dropped, leaving exactly one final newline" {
    assert_normalised 'a\n\n\n  \n\t\n' 'a\n'
}

@test "CRLF line endings become LF, and a lone carriage return at a line end is stripped" {
    assert_normalised 'a\r\nb \r\n\r\nc\r' 'a\nb\n\nc\n'
}

@test "vertical tabs and form feeds at a line end are stripped, but not inside a line" {
    assert_normalised 'a\v\f\nb\fc\n' 'a\nb\fc\n'
}

@test "an empty or blank-only file becomes empty" {
    assert_normalised '' ''
    assert_normalised '\n\n  \n' ''
}

@test "a normalised file is unchanged by a second sync" {
    assert_normalised 'a \r\nb \342\200\224 c\n\n' 'a\nb - c\n'
    cp "${DEST}/owner-repo/file.md" "${FAKE_UPSTREAM}/owner/repo/${ONE}/file.md"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    cmp "${BATS_TEST_TMPDIR}/expected" "${DEST}/owner-repo/file.md"
}

@test "each repository is fetched once, anonymously, at its pinned commit, with only its listed paths checked out" {
    upstream_file owner/repo "${ONE}" a.md 'a'
    upstream_file owner/repo "${ONE}" docs/b.md 'b'
    upstream_file owner/repo "${ONE}" unlisted.md 'not taken'
    upstream_file other/tool "${TWO}" LICENSE 'licence'
    write_manifest \
        "$(row owner/repo "${ONE}" a.md a.md)" \
        "$(row other/tool "${TWO}" LICENSE LICENSE Apache-2.0)" \
        "$(row owner/repo "${ONE}" docs/b.md b.md)"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    [ "$(grep -c ' fetch ' "${FAKE_GIT_LOG}")" -eq 2 ]
    grep -q -F 'remote add origin https://github.com/owner/repo.git' "${FAKE_GIT_LOG}"
    grep -q -F 'remote add origin https://github.com/other/tool.git' "${FAKE_GIT_LOG}"
    grep -q -F -- "-c credential.helper= fetch --quiet --depth 1 --no-tags origin ${ONE}" "${FAKE_GIT_LOG}"
    grep -q -F -- "-c credential.helper= fetch --quiet --depth 1 --no-tags origin ${TWO}" "${FAKE_GIT_LOG}"
    grep -q -F -- '-c credential.helper= checkout --quiet FETCH_HEAD -- a.md docs/b.md' "${FAKE_GIT_LOG}"
    [ "$(cat "${DEST}/owner-repo/b.md")" = "b" ]
    [ "$(cat "${DEST}/other-tool/LICENSE")" = "licence" ]
    [ ! -e "${DEST}/owner-repo/unlisted.md" ]
}

@test "a listed folder fails rather than being vendored" {
    upstream_file owner/repo "${ONE}" skill/SKILL.md 'skill'
    write_manifest "$(row owner/repo "${ONE}" skill vendored/skill)"

    assert_fails_unchanged "skill in owner/repo is not a regular file"
}

@test "stale files, stale folders and other entries are removed, and the manifest is kept" {
    one_file_manifest
    mkdir -p "${DEST}/owner-repo/old" "${DEST}/gone-repo" "${DEST}/.hidden"
    printf 'stale' >"${DEST}/owner-repo/old/stale.md"
    printf 'stale' >"${DEST}/gone-repo/file"
    printf 'stale' >"${DEST}/README.md"
    printf 'stale' >"${DEST}/..odd"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    [ "$(cd "${DEST}" && find . | LC_ALL=C sort | tr '\n' ' ')" = ". ./owner-repo ./owner-repo/a.md ./sources.md " ]
}

@test "a manifest that is not directly inside the destination fails and empties nothing" {
    local elsewhere="${BATS_TEST_TMPDIR}/elsewhere/sources.md"
    upstream_file owner/repo "${ONE}" a.md 'a'
    mkdir -p "${BATS_TEST_TMPDIR}/elsewhere" "${DEST}/sub"
    write_manifest_to "${elsewhere}" "$(row owner/repo "${ONE}" a.md a.md)"
    write_manifest_to "${DEST}/sub/sources.md" "$(row owner/repo "${ONE}" a.md a.md)"
    printf 'old' >"${DEST}/keep.md"

    assert_fails_with "The manifest must be directly inside the destination folder" "${elsewhere}" "${DEST}"
    assert_fails_with "The manifest must be directly inside the destination folder" "${DEST}/sub/sources.md" "${DEST}"
    [ "$(cat "${DEST}/keep.md")" = "old" ]
    [ ! -s "${FAKE_GIT_LOG}" ]
}

@test "a manifest reached through a different spelling of the destination is accepted" {
    one_file_manifest
    ln -s "${DEST}" "${BATS_TEST_TMPDIR}/alias"
    cd "${BATS_TEST_TMPDIR}"

    run sh "${SCRIPT}" upstream/sources.md ./alias/

    [ "${status}" -eq 0 ]
    [ "$(cat "${DEST}/owner-repo/a.md")" = "a" ]
    [ -f "${DEST}/sources.md" ]
}

@test "a repository whose folder would take the manifest's name fails" {
    local manifest="${DEST}/owner-repo"
    write_manifest_to "${manifest}" "$(row owner/repo "${ONE}" a.md a.md)"

    assert_fails_with "owner-repo:7: owner/repo would replace the manifest owner-repo" "${manifest}" "${DEST}"
    [ -f "${manifest}" ]
}

@test "a second run with nothing changed upstream changes nothing" {
    upstream_file owner/repo "${ONE}" a.md 'a'
    upstream_file owner/repo "${ONE}" docs/b.md 'b'
    write_manifest "$(row owner/repo "${ONE}" a.md a.md)" "$(row owner/repo "${ONE}" docs/b.md docs/b.md)"
    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"
    [ "${status}" -eq 0 ]
    cp -R "${DEST}" "${BATS_TEST_TMPDIR}/first"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    diff -r "${BATS_TEST_TMPDIR}/first" "${DEST}"
}

@test "a commit that cannot be fetched fails and leaves the destination unchanged" {
    upstream_file owner/repo "${ONE}" a.md 'a'
    write_manifest "$(row owner/repo "${ONE}" a.md a.md)" "$(row other/tool "${TWO}" b.md b.md)"
    mkdir -p "${DEST}/owner-repo"
    printf 'old' >"${DEST}/owner-repo/a.md"

    assert_fails_with "Could not fetch other/tool at ${TWO}" "${MANIFEST}" "${DEST}"
    [ "$(cat "${DEST}/owner-repo/a.md")" = "old" ]
}

@test "a path missing at the commit fails and leaves the destination unchanged" {
    upstream_file owner/repo "${ONE}" a.md 'a'
    write_manifest "$(row owner/repo "${ONE}" a.md a.md)" "$(row owner/repo "${ONE}" missing.md missing.md)"

    assert_fails_unchanged "Could not check out the listed paths of owner/repo at ${ONE}"
}

@test "a fetched symbolic link fails rather than being vendored" {
    mkdir -p "${FAKE_UPSTREAM}/owner/repo/${ONE}"
    ln -s /etc/passwd "${FAKE_UPSTREAM}/owner/repo/${ONE}/link.md"
    write_manifest "$(row owner/repo "${ONE}" link.md link.md)"

    assert_fails_with "link.md in owner/repo is not a regular file" "${MANIFEST}" "${DEST}"
    [ ! -e "${DEST}/owner-repo" ]
}

@test "a manifest with no table fails" {
    printf '# Upstream Sources\n\nNo table here.\n' >"${MANIFEST}"

    assert_fails_with "No manifest table" "${MANIFEST}" "${DEST}"
}

@test "a manifest table with no rows fails" {
    write_manifest

    assert_fails_with "has no entries" "${MANIFEST}" "${DEST}"
}

@test "a manifest with two tables fails" {
    write_manifest "$(row owner/repo "${ONE}" a.md a.md)"
    printf '| Repository | Commit | Path | Destination | Licence |\n| --- | --- | --- | --- | --- |\n' >>"${MANIFEST}"

    assert_fails_with "More than one manifest table" "${MANIFEST}" "${DEST}"
}

@test "a manifest table with no separator row fails" {
    printf '| Repository | Commit | Path | Destination | Licence |\n%s\n' "$(row owner/repo "${ONE}" a.md a.md)" >"${MANIFEST}"

    assert_fails_with "sources.md:2: a manifest row must have exactly five cells" "${MANIFEST}" "${DEST}"
}

@test "a manifest with Windows line endings is read" {
    one_file_manifest
    sed 's/$/\r/' "${MANIFEST}" >"${MANIFEST}.crlf"
    mv "${MANIFEST}.crlf" "${MANIFEST}"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    [ "$(cat "${DEST}/owner-repo/a.md")" = "a" ]
}

@test "a row with too few cells fails" {
    assert_row_fails_with "sources.md:7: a manifest row must have exactly five cells" "| \`owner/repo\` | \`${ONE}\` | \`a.md\` | MIT |"
}

@test "a row with too many cells fails" {
    assert_row_fails_with "sources.md:7: a manifest row must have exactly five cells" "$(row owner/repo "${ONE}" a.md a.md) extra |"
}

@test "a row without a closing pipe fails" {
    assert_row_fails_with "a manifest row must have exactly five cells" "| \`owner/repo\` | \`${ONE}\` | \`a.md\` | \`a.md\` | MIT"
}

@test "a row with an empty cell fails" {
    assert_row_fails_with "sources.md:7: a manifest cell is empty or holds a tab" "| \`owner/repo\` | \`${ONE}\` | \`a.md\` |  | MIT |"
}

@test "a row with a tab inside a cell fails" {
    assert_row_fails_with "a manifest cell is empty or holds a tab" "$(row owner/repo "${ONE}" "a	b.md" a.md)"
}

@test "a last row without a leading pipe fails and changes nothing" {
    upstream_file owner/repo "${ONE}" a.md 'a'
    write_manifest "$(row owner/repo "${ONE}" a.md a.md)" "\`owner/repo\` | \`${ONE}\` | \`a.md\` | \`b.md\` | MIT |"

    assert_fails_unchanged "sources.md:8: a manifest row must start with |"
    [ ! -s "${FAKE_GIT_LOG}" ]
}

@test "a middle row without a leading pipe fails and removes no vendored folder" {
    upstream_file owner/repo "${ONE}" a.md 'a'
    upstream_file other/repo "${ONE}" b.md 'b'
    write_manifest "$(row owner/repo "${ONE}" a.md a.md)" \
        "owner/repo | ${ONE} | a.md | c.md | MIT" \
        "$(row other/repo "${ONE}" b.md b.md)"
    mkdir -p "${DEST}/other-repo"
    printf 'vendored' >"${DEST}/other-repo/b.md"

    assert_fails_unchanged "sources.md:8: a manifest row must start with |"
    [ "$(cat "${DEST}/other-repo/b.md")" = "vendored" ]
    [ ! -s "${FAKE_GIT_LOG}" ]
}

@test "a block of rows after a blank line fails and removes no vendored folder" {
    upstream_file owner/repo "${ONE}" a.md 'a'
    upstream_file other/repo "${ONE}" b.md 'b'
    write_manifest "$(row owner/repo "${ONE}" a.md a.md)" "" "$(row other/repo "${ONE}" b.md b.md)"
    mkdir -p "${DEST}/other-repo"
    printf 'vendored' >"${DEST}/other-repo/b.md"

    assert_fails_unchanged "sources.md:9: a | row after the end of the manifest table"
    [ "$(cat "${DEST}/other-repo/b.md")" = "vendored" ]
    [ ! -s "${FAKE_GIT_LOG}" ]
}

@test "prose holding a pipe, but not starting with one, after the table is not taken for a row" {
    one_file_manifest
    printf 'Text with `a | b` inside.\n' >>"${MANIFEST}"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    [ -f "${DEST}/owner-repo/a.md" ]
}

@test "a repository that is not owner/name fails" {
    local repository
    for repository in owner owner/repo/extra /repo owner/ -owner/repo owner/-repo .owner/repo owner/.repo "own er/repo" 'owner/repo;id' 'owner/rép'; do
        assert_row_fails_with "repository is not owner/name: ${repository}" "$(row "${repository}" "${ONE}" a.md a.md)"
    done
}

@test "a commit that is not a full lower-case SHA fails" {
    assert_row_fails_with "commit is not a full 40-character SHA: 1234567" "$(row owner/repo 1234567 a.md a.md)"
    assert_row_fails_with "commit is not a lower-case hex SHA: ABCDEF1234ABCDEF1234ABCDEF1234ABCDEF1234" "$(row owner/repo ABCDEF1234ABCDEF1234ABCDEF1234ABCDEF1234 a.md a.md)"
    assert_row_fails_with "commit is not a lower-case hex SHA: main" "$(row owner/repo main a.md a.md)"
    assert_row_fails_with "commit is not a full 40-character SHA: ${ONE}1" "$(row owner/repo "${ONE}1" a.md a.md)"
}

@test "a path or destination that is not a plain relative path fails" {
    local bad
    for bad in /etc/passwd -a.md a/ a//b 'a b.md' 'a*.md' 'a?.md' '[a].md' "a'.md" 'a"b.md' 'é.md'; do
        assert_row_fails_with "path is not a plain relative path: ${bad}" "$(row owner/repo "${ONE}" "${bad}" a.md)"
        assert_row_fails_with "destination is not a plain relative path: ${bad}" "$(row owner/repo "${ONE}" a.md "${bad}")"
    done
}

@test "a path or destination with a . or .. segment fails" {
    local bad
    for bad in .. ../a.md a/../../b.md a/./b.md . ./a.md a/..; do
        assert_row_fails_with "path has a . or .. segment: ${bad}" "$(row owner/repo "${ONE}" "${bad}" a.md)"
        assert_row_fails_with "destination has a . or .. segment: ${bad}" "$(row owner/repo "${ONE}" a.md "${bad}")"
    done
}

@test "a destination with a .claude segment or a segment starting with .git fails, in any letter case" {
    local bad
    for bad in .claude/commands/a.md commands/.claude/a.md .Claude/a.md .claude .git/hooks/pre-commit a/.GIT/config .github/a.md; do
        assert_row_fails_with "destination must not have a .claude segment or a segment starting with .git: ${bad}" "$(row owner/repo "${ONE}" a.md "${bad}")"
    done
}

@test "a destination that is git configuration fails and leaves the destination unchanged" {
    local bad
    for bad in .gitignore .gitattributes sub/.gitmodules .GitIgnore; do
        one_file_manifest "${bad}"
        assert_fails_unchanged "destination must not have a .claude segment or a segment starting with .git: ${bad}"
    done
}

@test "a destination that is a CLAUDE.md or CLAUDE.local.md file or folder fails and leaves the destination unchanged" {
    local bad
    for bad in CLAUDE.md sub/claude.md CLAUDE.local.md sub/Claude.Local.md claude.md/a.md; do
        one_file_manifest "${bad}"
        assert_fails_unchanged "destination must not have a CLAUDE.md or CLAUDE.local.md segment: ${bad}"
    done
}

@test "a destination whose name only contains .claude, .git or CLAUDE.md as part of a name is allowed" {
    upstream_file owner/repo "${ONE}" a.md 'a'
    write_manifest "$(row owner/repo "${ONE}" a.md .claudex/a.md)" \
        "$(row owner/repo "${ONE}" a.md claude-notes.md)" \
        "$(row owner/repo "${ONE}" a.md gitlab.md)" \
        "$(row owner/repo "${ONE}" a.md x.gitignore)" \
        "$(row owner/repo "${ONE}" a.md xclaude.md)" \
        "$(row owner/repo "${ONE}" a.md claude.mdx)" \
        "$(row owner/repo "${ONE}" a.md CLAUDE.local.md.txt)"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    local name
    for name in .claudex/a.md claude-notes.md gitlab.md x.gitignore xclaude.md claude.mdx CLAUDE.local.md.txt; do
        [ -f "${DEST}/owner-repo/${name}" ]
    done
}

@test "a licence that is not an SPDX identifier fails" {
    assert_row_fails_with "licence is not an SPDX identifier: MIT/X11" "$(row owner/repo "${ONE}" a.md a.md 'MIT/X11')"
    assert_row_fails_with "licence is not an SPDX identifier: MIT OR Apache-2.0" "$(row owner/repo "${ONE}" a.md a.md 'MIT OR Apache-2.0')"
}

@test "a repository pinned to two commits fails" {
    assert_row_fails_with "sources.md:8: owner/repo is pinned to ${ONE} on an earlier row, not ${TWO}" \
        "$(row owner/repo "${ONE}" a.md a.md)" "$(row owner/repo "${TWO}" b.md b.md)"
}

@test "two rows with the same destination fail" {
    assert_row_fails_with "sources.md:8: destination a.md is listed twice for owner/repo" \
        "$(row owner/repo "${ONE}" a.md a.md)" "$(row owner/repo "${ONE}" b.md a.md)"
}

@test "two repositories that map to the same folder fail" {
    assert_row_fails_with "sources.md:8: a/b-c would share the folder a-b-c with another repository" \
        "$(row a-b/c "${ONE}" a.md a.md)" "$(row a/b-c "${TWO}" a.md a.md)"
}

@test "no argument, one argument and three arguments fail with the usage" {
    assert_fails_with "Usage: sync-upstream-sources.sh <manifest> <destination>"
    assert_fails_with "Usage: sync-upstream-sources.sh <manifest> <destination>" "${MANIFEST}"
    assert_fails_with "Usage: sync-upstream-sources.sh <manifest> <destination>" "${MANIFEST}" "${DEST}" extra
}

@test "an empty argument fails" {
    assert_fails_with "Manifest must not be empty" "" "${DEST}"
    assert_fails_with "Destination must not be empty" "${MANIFEST}" ""
}

@test "a missing manifest or destination fails" {
    write_manifest "$(row owner/repo "${ONE}" a.md a.md)"

    assert_fails_with "Manifest not found: ${BATS_TEST_TMPDIR}/absent.md" "${BATS_TEST_TMPDIR}/absent.md" "${DEST}"
    assert_fails_with "Destination folder not found: ${BATS_TEST_TMPDIR}/absent" "${MANIFEST}" "${BATS_TEST_TMPDIR}/absent"
}

@test "folder names with spaces, quotes, glob characters and non-ASCII text are handled" {
    local odd="${BATS_TEST_TMPDIR}/up stream 'q\" [a]*? é"
    mkdir -p "${odd}"
    upstream_file owner/repo "${ONE}" a.md 'a'
    write_manifest_to "${odd}/sources.md" "$(row owner/repo "${ONE}" a.md a.md)"
    printf 'stale' >"${odd}/stale.md"

    run sh "${SCRIPT}" "${odd}/sources.md" "${odd}"

    [ "${status}" -eq 0 ]
    [ "$(cat "${odd}/owner-repo/a.md")" = "a" ]
    [ ! -e "${odd}/stale.md" ]
    [ -f "${odd}/sources.md" ]
}

@test "names with a leading - are read as paths, not options" {
    mkdir -p "${BATS_TEST_TMPDIR}/-dest"
    upstream_file owner/repo "${ONE}" a.md 'a'
    cd "${BATS_TEST_TMPDIR}"
    write_manifest_to ./-dest/sources.md "$(row owner/repo "${ONE}" a.md a.md)"

    run sh "${SCRIPT}" -dest/sources.md -dest

    [ "${status}" -eq 0 ]
    [ "$(cat "${BATS_TEST_TMPDIR}/-dest/owner-repo/a.md")" = "a" ]
    [ -f "${BATS_TEST_TMPDIR}/-dest/sources.md" ]
}

@test "a folder name with a newline inside it is handled" {
    local odd="${BATS_TEST_TMPDIR}/up"$'\n'"stream"
    mkdir -p "${odd}"
    upstream_file owner/repo "${ONE}" a.md 'a'
    write_manifest_to "${odd}/sources.md" "$(row owner/repo "${ONE}" a.md a.md)"
    printf 'stale' >"${odd}/stale.md"

    run sh "${SCRIPT}" "${odd}/sources.md" "${odd}"

    [ "${status}" -eq 0 ]
    [ "$(cat "${odd}/owner-repo/a.md")" = "a" ]
    [ ! -e "${odd}/stale.md" ]
    [ -f "${odd}/sources.md" ]
}

@test "a destination whose name only adds a trailing newline is not taken for the manifest's folder" {
    local other="${DEST}"$'\n'
    mkdir -p "${other}"
    printf 'keep' >"${other}/keep.md"
    write_manifest "$(row owner/repo "${ONE}" a.md a.md)"

    assert_fails_with "The manifest must be directly inside the destination folder" "${MANIFEST}" "${other}"
    [ "$(cat "${other}/keep.md")" = "keep" ]
    [ ! -s "${FAKE_GIT_LOG}" ]
}

@test "a manifest cell too long to pass on as an argument fails and changes nothing" {
    local long
    long="$(head -c 200000 /dev/zero | tr '\0' a)"

    assert_row_fails_with "sources.md:7: a manifest cell is longer than 1024 characters" \
        "$(row owner/repo "${ONE}" a.md "${long}")"
}

@test "a manifest cell of exactly 1024 characters is accepted" {
    local segment target
    # Four 250-character folders and a 20-character file name, each under the 255-byte name limit: 1024 in all.
    segment="$(head -c 250 /dev/zero | tr '\0' a)"
    target="${segment}/${segment}/${segment}/${segment}/bbbbbbbbbbbbbbbbb.md"
    [ "${#target}" -eq 1024 ]
    one_file_manifest "${target}"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    [ "$(cat "${DEST}/owner-repo/${target}")" = "a" ]
}

@test "an upstream file larger than the argument size limit is copied in full" {
    mkdir -p "${FAKE_UPSTREAM}/owner/repo/${ONE}"
    head -c 200000 /dev/zero | tr '\0' a >"${FAKE_UPSTREAM}/owner/repo/${ONE}/big.md"
    { head -c 200000 /dev/zero | tr '\0' a; printf '\n'; } >"${BATS_TEST_TMPDIR}/expected"
    write_manifest "$(row owner/repo "${ONE}" big.md big.md)"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    cmp "${BATS_TEST_TMPDIR}/expected" "${DEST}/owner-repo/big.md"
}

@test "on a terminal, progress and success are shown in colour" {
    one_file_manifest

    run env SCRIPT="${SCRIPT}" MANIFEST="${MANIFEST}" DEST="${DEST}" script -qec 'sh "${SCRIPT}" "${MANIFEST}" "${DEST}"' /dev/null

    [ "${status}" -eq 0 ]
    [[ "${output}" == *$'\033[32m\xe2\x86\x92\033[0m Fetching owner/repo'* ]]
    [[ "${output}" == *$'\033[32m\xe2\x9c\x93\033[0m Synced 1 file(s)'* ]]
}

@test "a temporary folder that cannot be created fails" {
    write_manifest "$(row owner/repo "${ONE}" a.md a.md)"
    printf '#!/bin/sh\nexit 1\n' >"${BATS_TEST_TMPDIR}/bin/mktemp"
    chmod +x "${BATS_TEST_TMPDIR}/bin/mktemp"

    assert_fails_with "Could not create a temporary folder" "${MANIFEST}" "${DEST}"
}

@test "a terminate signal stops the sync with a failure, removes its temporary folder and changes nothing" {
    one_file_manifest
    printf 'old' >"${DEST}/keep.md"
    mkdir -p "${BATS_TEST_TMPDIR}/tmp"
    printf '#!/bin/sh\nkill -TERM "${PPID}"\n' >"${BATS_TEST_TMPDIR}/bin/git"

    TMPDIR="${BATS_TEST_TMPDIR}/tmp" run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 1 ]
    [ -z "$(ls -A "${BATS_TEST_TMPDIR}/tmp")" ]
    [ "$(cat "${DEST}/keep.md")" = "old" ]
}

@test "a repository that cannot be created fails and leaves the destination unchanged" {
    one_file_manifest

    fail_git_on init
    assert_fails_unchanged "Could not create a repository for owner/repo"
}

@test "a remote that cannot be added fails and leaves the destination unchanged" {
    one_file_manifest

    fail_git_on remote
    assert_fails_unchanged "Could not add the remote for owner/repo"
}

@test "a manifest that cannot be read fails and leaves the destination unchanged" {
    skip_as_root
    write_manifest "$(row owner/repo "${ONE}" a.md a.md)"
    chmod 000 "${MANIFEST}"

    assert_fails_unchanged "Could not read ${MANIFEST}"
    [ ! -s "${FAKE_GIT_LOG}" ]
}

@test "a destination that cannot be entered fails" {
    skip_as_root
    local elsewhere="${BATS_TEST_TMPDIR}/elsewhere/sources.md"
    mkdir -p "${BATS_TEST_TMPDIR}/elsewhere"
    write_manifest_to "${elsewhere}" "$(row owner/repo "${ONE}" a.md a.md)"
    printf 'old' >"${DEST}/keep.md"
    chmod 600 "${DEST}"

    assert_fails_with "Could not resolve ${DEST}" "${elsewhere}" "${DEST}"
    chmod 755 "${DEST}"
    [ "$(cat "${DEST}/keep.md")" = "old" ]
}

@test "a staging folder that cannot be created fails and leaves the destination unchanged" {
    one_file_manifest
    fail_command mkdir /out/owner-repo

    assert_fails_unchanged "Could not create "
    [[ "${output}" == *"/out/owner-repo"* ]]
    [[ "${output}" != *"/out/owner-repo/"* ]]
}

@test "a destination's parent folder that cannot be created fails and leaves the destination unchanged" {
    one_file_manifest sub/a.md
    fail_command mkdir /out/owner-repo/sub

    assert_fails_unchanged "Could not create "
    [[ "${output}" == *"/out/owner-repo/sub"* ]]
}

@test "a file that cannot be copied to the staging folder fails and leaves the destination unchanged" {
    one_file_manifest
    fail_command awk /clone/owner-repo/a.md

    assert_fails_unchanged "Could not copy a.md from owner/repo"
}

@test "a folder that cannot be copied into the destination fails and keeps the manifest" {
    one_file_manifest
    fail_command cp "${DEST}/owner-repo"

    assert_fails_with "Could not copy owner-repo into ${DEST}" "${MANIFEST}" "${DEST}"
    [ -f "${MANIFEST}" ]
}

@test "a stale entry that cannot be removed fails and keeps the manifest" {
    one_file_manifest
    printf 'stale' >"${DEST}/stale.md"
    fail_command rm "${DEST}/stale.md"

    assert_fails_with "Could not remove ${DEST}/stale.md" "${MANIFEST}" "${DEST}"
    [ -f "${MANIFEST}" ]
    [ ! -e "${DEST}/owner-repo" ]
}

@test "the manifest in this repository lists exactly the files vendored in ai/upstream" {
    local repository commit path target
    # Rebuild each upstream repository from the vendored copies, then sync into an empty folder and compare.
    while IFS=$'\t' read -r repository commit path target; do
        mkdir -p "$(dirname "${FAKE_UPSTREAM}/${repository}/${commit}/${path}")"
        cp "${REPO_DIR}/ai/upstream/${repository%%/*}-${repository#*/}/${target}" "${FAKE_UPSTREAM}/${repository}/${commit}/${path}"
    done < <(awk -F '|' '
        found && /^\|/ { for (i = 2; i <= 5; i++) { gsub(/^[ \t`]+|[ \t`]+$/, "", $i) }; print $2 "\t" $3 "\t" $4 "\t" $5; next }
        /^\| Repository \| Commit \| Path \| Destination \| Licence \|$/ { found = 1; getline; next }
        found { exit }
    ' "${REPO_DIR}/ai/upstream/sources.md")
    cp "${REPO_DIR}/ai/upstream/sources.md" "${MANIFEST}"

    run sh "${SCRIPT}" "${MANIFEST}" "${DEST}"

    [ "${status}" -eq 0 ]
    diff -r "${REPO_DIR}/ai/upstream" "${DEST}"
}

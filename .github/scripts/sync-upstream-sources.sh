#!/bin/sh
# Mirrors the third-party files listed in an upstream sources manifest.
#
# Usage: sync-upstream-sources.sh <manifest> <destination>
#
#   manifest     the Markdown manifest, for example ai/upstream/sources.md
#   destination  the folder to mirror into, which must directly hold the
#                manifest, for example ai/upstream
#
# The manifest holds one table whose header row is
#   | Repository | Commit | Path | Destination | Licence |
# with one row per file. Every row starts and ends with |, and the rows follow
# the separator row with no blank line between them: a row with no leading |,
# or any | row after the table has ended, is refused rather than dropped. Each
# repository is fetched once, at its pinned commit,
# over anonymous HTTPS with any credential helper switched off, and only the
# listed paths are checked out. Each file is copied to
# <destination>/<owner>-<repo>/<Destination>, identical to upstream except for
# whitespace and dashes: trailing whitespace (spaces, tabs, carriage returns,
# vertical tabs and form feeds) is stripped from every line, so CRLF line endings
# become LF, and the file ends with exactly one newline, with trailing blank
# lines dropped (a file with no other content becomes empty). That is what the
# trailing-whitespace and end-of-file-fixer commit hooks would do, so a hook run
# after a sync changes nothing. Every em dash (U+2014) and en dash (U+2013) is
# replaced with a plain -, keeping the text around it, because no file in this
# repository may hold either character, vendored files included. Each <owner>-<repo> folder is replaced whole,
# and every other entry in <destination> except the manifest itself is removed,
# so the folder always matches the manifest exactly.
#
# Nothing in <destination> changes unless every row is valid and every file
# was fetched. A row is refused when a cell is longer than 1024 characters,
# its repository is not owner/name, its commit is not a full lower-case SHA,
# a path is absolute, has an empty, . or
# .. segment or a leading -, a destination has a .claude, CLAUDE.md or
# CLAUDE.local.md segment or a segment starting with .git, in any letter case
# (a vendored file must never become live Claude Code instructions or
# configuration, or git configuration such as .gitignore), its
# licence is not an SPDX-style identifier, one repository is pinned to two
# commits, two rows share a destination, or a repository's folder would take
# the manifest's name. A fetched path that is not a regular file (a folder or a
# symbolic link) is refused as well.

die() {
    if [ -t 2 ]; then
        printf '\n\033[31m✗\033[0m %s\n' "$*" >&2
    else
        printf '\n✗ %s\n' "$*" >&2
    fi
    exit 1
}

success() {
    if [ -t 1 ]; then
        printf '\n\033[32m✓\033[0m %s\n' "$*"
    else
        printf '\n✓ %s\n' "$*"
    fi
}

info() {
    if [ -t 1 ]; then
        printf '\n\033[32m→\033[0m %s\n' "$*"
    else
        printf '\n→ %s\n' "$*"
    fi
}

[ "$#" -eq 2 ] || die "Usage: sync-upstream-sources.sh <manifest> <destination>"

manifest=$1
destination=$2

[ -n "${manifest}" ] || die "Manifest must not be empty"
[ -n "${destination}" ] || die "Destination must not be empty"

# A leading - would be read as an option by the commands below, so such a name is passed as a path.
case "${manifest}" in
    -*) manifest="./${manifest}" ;;
esac
case "${destination}" in
    -*) destination="./${destination}" ;;
esac

[ -f "${manifest}" ] || die "Manifest not found: ${manifest}"
[ -d "${destination}" ] || die "Destination folder not found: ${destination}"

# Everything in the destination except the manifest is replaced, so the manifest must sit directly in it: a wrong
# destination argument then fails here instead of emptying an unrelated folder.
manifest_name=$(basename "${manifest}")
# Command substitution drops every trailing newline, so a folder whose name ends in one would resolve to the same
# path as the folder without it; printing x after pwd keeps those newlines, and %?x then drops x and pwd's own one.
destination_dir=$(cd "${destination}" && pwd -P && printf x) || die "Could not resolve ${destination}"
destination_dir=${destination_dir%?x}
manifest_parent=$(dirname "${manifest}" && printf x)
manifest_parent=${manifest_parent%?x}
# The -f check above already needed search permission on the manifest's folder, so this cd cannot fail; if it did,
# the empty result would not equal the resolved destination and the check below would refuse the run.
manifest_dir=$(cd "${manifest_parent}" && pwd -P && printf x)
manifest_dir=${manifest_dir%?x}
[ "${manifest_dir}" = "${destination_dir}" ] || die "The manifest must be directly inside the destination folder: ${manifest} is not in ${destination}"

work=$(mktemp -d) || die "Could not create a temporary folder"
trap 'rm -rf "${work}"' EXIT
trap 'exit 1' HUP INT TERM

tab=$(printf '\t')

# Prints R <line> <repository> <commit> <path> <destination> <licence> for each row of the manifest table, or a
# single B (malformed row), P (row with no leading |), A (| row after the table ended), E (empty cell), L (cell too
# long), N (no table) or M (more than one table) line for the first problem. The table ends at the first line that
# holds no |, so a row written without its leading | (which GitHub still renders as a row) is refused rather than
# silently ending the table, and so is any later | row, such as a second block of rows after a blank line, which
# would otherwise be dropped and its vendored files deleted. Cells are passed to grep, awk, dirname and git as arguments below, so each is capped at 1024
# characters, well under the per-argument limit.
# shellcheck disable=SC2016 # the backticks are literal characters to strip, not command substitution
parse='
function cell(s) {
    gsub(/^[ \t]+|[ \t]+$/, "", s)
    if (s ~ /^`[^`]*`$/) {
        s = substr(s, 2, length(s) - 2)
    }
    return s
}
{ sub(/\r$/, "") }
!intable {
    squeezed = $0
    gsub(/[ \t]/, "", squeezed)
    if (squeezed == "|Repository|Commit|Path|Destination|Licence|") {
        if (tables) {
            print "M\t0"
            failed = 1
            exit
        }
        tables = 1
        intable = 1
        separator = 1
    } else if (tables && $0 ~ /^[ \t]*\|/) {
        print "A\t" FNR
        failed = 1
        exit
    }
    next
}
separator {
    separator = 0
    if ($0 !~ /^[ \t]*\|[ \t:|-]+\|[ \t]*$/) {
        print "B\t" FNR
        exit
    }
    next
}
/^[ \t]*\|/ {
    if (NF != 7) {
        print "B\t" FNR
        exit
    }
    row = "R\t" FNR
    for (i = 2; i <= 6; i++) {
        value = cell($i)
        if (value == "" || value ~ /\t/) {
            print "E\t" FNR
            exit
        }
        if (length(value) > 1024) {
            print "L\t" FNR
            exit
        }
        row = row "\t" value
    }
    print row
    next
}
/\|/ {
    print "P\t" FNR
    failed = 1
    exit
}
{ intable = 0 }
END {
    if (!failed && tables == 0) {
        print "N\t0"
    }
}
'

awk -F '|' "${parse}" "${manifest}" >"${work}/parsed" || die "Could not read ${manifest}"

problem=$(grep -v "^R${tab}" "${work}/parsed" | head -n 1)
case "${problem}" in
    B*) die "${manifest}:${problem#B"${tab}"}: a manifest row must have exactly five cells" ;;
    P*) die "${manifest}:${problem#P"${tab}"}: a manifest row must start with |" ;;
    A*) die "${manifest}:${problem#A"${tab}"}: a | row after the end of the manifest table; keep every row in the one table, with no blank line between rows" ;;
    E*) die "${manifest}:${problem#E"${tab}"}: a manifest cell is empty or holds a tab" ;;
    L*) die "${manifest}:${problem#L"${tab}"}: a manifest cell is longer than 1024 characters" ;;
    N*) die "No manifest table (| Repository | Commit | Path | Destination | Licence |) found in ${manifest}" ;;
    M*) die "More than one manifest table found in ${manifest}" ;;
esac

grep -q "^R${tab}" "${work}/parsed" || die "The manifest table in ${manifest} has no entries"

# check_relative <where> <what> <value>: fails unless value is a relative path of plain segments.
check_relative() {
    case "$3" in
        */ | /* | -* | *//* | *[!A-Za-z0-9._/-]*) die "$1: $2 is not a plain relative path: $3" ;;
    esac
    case "/$3/" in
        */./* | */../*) die "$1: $2 has a . or .. segment: $3" ;;
    esac
}

: >"${work}/rows"
: >"${work}/pins"
: >"${work}/targets"

while IFS="${tab}" read -r kind line repository commit path target licence; do
    [ "${kind}" = "R" ] || continue
    where="${manifest}:${line}"

    case "${repository}" in
        */*/* | .* | -* | */.* | */-* | */ | *[!A-Za-z0-9._/-]*) die "${where}: repository is not owner/name: ${repository}" ;;
        ?*/?*) ;;
        *) die "${where}: repository is not owner/name: ${repository}" ;;
    esac

    case "${commit}" in
        *[!0-9a-f]*) die "${where}: commit is not a lower-case hex SHA: ${commit}" ;;
    esac
    [ "${#commit}" -eq 40 ] || die "${where}: commit is not a full 40-character SHA: ${commit}"

    check_relative "${where}" "path" "${path}"
    check_relative "${where}" "destination" "${target}"

    case "/$(printf '%s' "${target}" | tr '[:upper:]' '[:lower:]')/" in
        */.claude/* | */.git*) die "${where}: destination must not have a .claude segment or a segment starting with .git: ${target}" ;;
        */claude.md/* | */claude.local.md/*) die "${where}: destination must not have a CLAUDE.md or CLAUDE.local.md segment: ${target}" ;;
    esac

    case "${licence}" in
        *[!A-Za-z0-9.+-]*) die "${where}: licence is not an SPDX identifier: ${licence}" ;;
    esac

    folder="${repository%%/*}-${repository#*/}"

    pinned=$(awk -v repository="${repository}" '$1 == repository { print $2; exit }' "${work}/pins")
    if [ -z "${pinned}" ]; then
        [ "${folder}" != "${manifest_name}" ] || die "${where}: ${repository} would replace the manifest ${manifest_name}"
        if awk -v folder="${folder}" '$3 == folder { found = 1 } END { exit !found }' "${work}/pins"; then
            die "${where}: ${repository} would share the folder ${folder} with another repository"
        fi
        printf '%s %s %s\n' "${repository}" "${commit}" "${folder}" >>"${work}/pins"
    elif [ "${pinned}" != "${commit}" ]; then
        die "${where}: ${repository} is pinned to ${pinned} on an earlier row, not ${commit}"
    fi

    if grep -q -F -x -e "${folder}/${target}" "${work}/targets"; then
        die "${where}: destination ${target} is listed twice for ${repository}"
    fi
    printf '%s\n' "${folder}/${target}" >>"${work}/targets"

    printf '%s\t%s\t%s\n' "${repository}" "${path}" "${target}" >>"${work}/rows"
done <"${work}/parsed"

export GIT_TERMINAL_PROMPT=0

# fetch_repository <repository> <commit> <folder>: checks the repository's listed paths out into ${work}/clone/<folder>.
fetch_repository() {
    name=$1
    pin=$2
    clone="${work}/clone/$3"

    info "Fetching ${name} at ${pin}"

    git init -q "${clone}" || die "Could not create a repository for ${name}"
    git -C "${clone}" remote add origin "https://github.com/${name}.git" || die "Could not add the remote for ${name}"
    git -C "${clone}" -c credential.helper= fetch --quiet --depth 1 --no-tags origin "${pin}" || die "Could not fetch ${name} at ${pin}"

    # The positional parameters are reused as the list of paths, which POSIX sh has no array for.
    set --
    while IFS="${tab}" read -r repository path target; do
        if [ "${repository}" = "${name}" ]; then
            set -- "$@" "${path}"
        fi
    done <"${work}/rows"

    git -C "${clone}" -c credential.helper= checkout --quiet FETCH_HEAD -- "$@" || die "Could not check out the listed paths of ${name} at ${pin}"
}

# Replaces every em dash (U+2014) and en dash (U+2013) with -, strips trailing whitespace from every line and drops
# trailing blank lines, holding blank lines back until a line with content follows; print ends each line with one
# newline, so a missing final newline is added. LC_ALL=C makes awk read bytes, so the dashes are matched by their
# UTF-8 bytes (octal 342 200 224 and 342 200 223) and all other non-ASCII text passes through unchanged.
# shellcheck disable=SC2016 # $0 is an awk field, not a shell expansion
normalise='
{ gsub("\342\200[\223\224]", "-") }
{ sub(/[ \t\r\v\f]+$/, "") }
$0 == "" { blank++; next }
{
    while (blank > 0) {
        print ""
        blank--
    }
    print
}
'

# copy_rows <repository> <folder>: copies the repository's checked-out paths to their destinations, normalised.
copy_rows() {
    name=$1
    clone="${work}/clone/$2"
    out="${work}/out/$2"
    mkdir -p "${out}" || die "Could not create ${out}"

    while IFS="${tab}" read -r repository path target; do
        [ "${repository}" = "${name}" ] || continue
        # A folder could nest differently depending on row order, and a link could point anywhere, so only files are taken.
        if [ -L "${clone}/${path}" ] || [ ! -f "${clone}/${path}" ]; then
            die "${path} in ${name} is not a regular file"
        fi
        parent=$(dirname "${out}/${target}")
        mkdir -p "${parent}" || die "Could not create ${parent}"
        LC_ALL=C awk "${normalise}" "${clone}/${path}" >"${out}/${target}" || die "Could not copy ${path} from ${name}"
    done <"${work}/rows"
}

info "Syncing upstream sources listed in ${manifest} into ${destination}"

# The functions read rows into repository, path and target, so this loop uses names of its own.
while read -r source source_commit source_folder; do
    fetch_repository "${source}" "${source_commit}" "${source_folder}"
    copy_rows "${source}" "${source_folder}"
done <"${work}/pins"

for entry in "${destination}"/* "${destination}"/.[!.]* "${destination}"/..?*; do
    [ -e "${entry}" ] || [ -L "${entry}" ] || continue
    [ "${entry##*/}" = "${manifest_name}" ] && continue
    rm -rf "${entry}" || die "Could not remove ${entry}"
done

while read -r _ _ folder; do
    cp -RP "${work}/out/${folder}" "${destination}/${folder}" || die "Could not copy ${folder} into ${destination}"
done <"${work}/pins"

success "Synced $(wc -l <"${work}/rows" | tr -d ' ') file(s) from $(wc -l <"${work}/pins" | tr -d ' ') upstream source(s) into ${destination}"

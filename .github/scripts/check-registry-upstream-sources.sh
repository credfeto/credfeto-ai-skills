#!/bin/sh
# Checks that the vendored upstream files the skill registry names for each skill match the files its protected
# adaptation rules name.
#
# Usage: check-registry-upstream-sources.sh
#
# Run from the root of the repository.
#
# The skill registry in ai/local/skills.instructions.md, which the skills agent
# may edit, lists each skill's sources in the third column of its row
# ("| [<skill>](...) | `<installed name>` | `<source>`, ... |"). The adaptation
# rules for vendored files live in ai/local/upstream-sources.instructions.md,
# which no reconcile agent may edit, under a "### <skill>" section: the heading
# and every line up to the next "#", "##" or "###" heading, so a "####"
# sub-heading stays part of it. Only backticked paths under ai/upstream/ count.
#
# For every skill named by a registry row or a "### " heading, the check fails
# with an annotation on the registry file when:
#   - the row and the section name different sets of ai/upstream/ files;
#   - the row names ai/upstream/ files but the skill has no section;
#   - the section names ai/upstream/ files but the skill has no row;
#   - the row names ai/upstream/ files but not
#     ai/local/upstream-sources.instructions.md, the pointer to its rules.
# An injected instruction could otherwise make a skill draw on an upstream file
# its reviewed rules do not cover, or drop the pointer to those rules.
#
# A skill name, from a row's link text or a "### " heading, must be a skill
# folder name (letters, digits, ".", "_" and "-" only), because it is used in
# an annotation.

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

# GitHub Actions error annotation on a file, so the problem is shown against it on the run summary.
annotate_file_error() {
    printf '::error file=%s::%s\n' "$1" "$2"
}

[ "$#" -eq 0 ] || die "Usage: check-registry-upstream-sources.sh"

registry_file="ai/local/skills.instructions.md"
rules_file="ai/local/upstream-sources.instructions.md"
rules_pointer="ai/local/upstream-sources.instructions.md"

# A missing file must fail rather than read as a registry or rules file that names nothing.
[ -f "${registry_file}" ] || die "Could not find ${registry_file}"
[ -f "${rules_file}" ] || die "Could not find ${rules_file}"

work=$(mktemp -d) || die "Could not create a temporary folder"
trap 'rm -rf "${work}"' EXIT
trap 'exit 1' HUP INT TERM

rows="${work}/rows"
row_names="${work}/row-names"
headings="${work}/headings"
skills="${work}/skills"
row_files="${work}/row-files"
section_files="${work}/section-files"

# Every line is compared without its trailing blanks or carriage return, so a row or heading matches however its line ends.
# Each registry row is printed as "<skill><TAB><sources column>".
# shellcheck disable=SC2016 # the awk program is single-quoted on purpose; $0 is awk's, not the shell's
registry_rows='
    {
        line = $0
        sub(/[ \t\r]+$/, "", line)
    }
    line ~ /^\| *\[[^]]*\]\(/ {
        split(line, cols, "|")
        name = cols[2]
        sub(/^ *\[/, "", name)
        sub(/\].*$/, "", name)
        print name "\t" cols[4]
    }
'
# shellcheck disable=SC2016 # the awk program is single-quoted on purpose; $0 is awk's, not the shell's
skill_names='
    {
        line = $0
        sub(/[ \t\r]+$/, "", line)
    }
    line ~ /^### / {
        sub(/^### +/, "", line)
        print line
    }
'
# shellcheck disable=SC2016 # the awk program is single-quoted on purpose; $0 is awk's, not the shell's
section_of='
    {
        line = $0
        sub(/[ \t\r]+$/, "", line)
    }
    in_section && line ~ /^(#|##|###) / { exit }
    line == "### " name { in_section = 1 }
    in_section { print line }
'
# shellcheck disable=SC2016 # the awk program is single-quoted on purpose; $1 and $2 are awk's, not the shell's
sources_of='
    BEGIN { FS = "\t" }
    $1 == name { print $2 }
'

# backticked_paths: prints each distinct backticked path in its input, one per line, sorted.
backticked_paths() {
    # shellcheck disable=SC2016 # the backticks are literal characters to match, not a command substitution
    grep -o '`[^`]*`' | tr -d '`' | sort -u
}

# upstream_files: prints each distinct backticked path under ai/upstream/ in its input, one per line, sorted; a bare
# ai/upstream/ names no file, so it is left out.
upstream_files() {
    backticked_paths | grep '^ai/upstream/.' || true
}

# joined <file>: prints the lines of <file> on one line, separated by ", ", so an annotation stays on one line.
joined() {
    awk 'NR > 1 { printf ", " } { printf "%s", $0 } END { print "" }' "$1"
}

awk "${registry_rows}" "${registry_file}" > "${rows}" || die "Could not read the skill registry rows in ${registry_file}"
cut -f 1 "${rows}" | sort -u > "${row_names}" || die "Could not list the skill registry rows in ${registry_file}"
awk "${skill_names}" "${rules_file}" > "${headings}" || die "Could not read the skill headings in ${rules_file}"
sort -u "${row_names}" "${headings}" >"${skills}" || die "Could not list the skills to check"

failed=0
checked=0
while IFS= read -r skill; do
    case "${skill}" in
        "" | *[!A-Za-z0-9._-]*)
            die "Skill name '${skill}' in ${registry_file} or ${rules_file} is not a skill folder name (letters, digits, '.', '_' and '-' only)"
            ;;
    esac

    row_sources=$(awk -v name="${skill}" "${sources_of}" "${rows}") || die "Could not read the ${skill} registry row"
    section=$(awk -v name="${skill}" "${section_of}" "${rules_file}") || die "Could not read the ${skill} section"
    printf '%s\n' "${row_sources}" | upstream_files > "${row_files}"
    printf '%s\n' "${section}" | upstream_files > "${section_files}"

    if [ ! -s "${row_files}" ] && [ ! -s "${section_files}" ]; then
        continue
    fi

    if [ -z "${section}" ]; then
        annotate_file_error "${registry_file}" "The ${skill} row in ${registry_file} names ai/upstream files ($(joined "${row_files}")) but ${rules_file} has no '### ${skill}' section"
        failed=1
        continue
    fi

    if [ ! -s "${row_files}" ] && ! grep -Fxq -- "${skill}" "${row_names}"; then
        annotate_file_error "${registry_file}" "The '### ${skill}' section in ${rules_file} names ai/upstream files ($(joined "${section_files}")) but ${registry_file} has no ${skill} row"
        failed=1
        continue
    fi

    skill_failed=0
    if ! cmp -s "${row_files}" "${section_files}"; then
        comm -23 "${row_files}" "${section_files}" > "${work}/only-row"
        comm -13 "${row_files}" "${section_files}" > "${work}/only-section"
        annotate_file_error "${registry_file}" "The ai/upstream files in the ${skill} row of ${registry_file} differ from those in its '### ${skill}' section in ${rules_file}; only in the row: [$(joined "${work}/only-row")]; only in the section: [$(joined "${work}/only-section")]"
        skill_failed=1
    fi

    if [ -s "${row_files}" ] && ! printf '%s\n' "${row_sources}" | backticked_paths | grep -Fxq -- "${rules_pointer}"; then
        annotate_file_error "${registry_file}" "The ${skill} row in ${registry_file} names ai/upstream files but not ${rules_pointer}, which holds their adaptation rules"
        skill_failed=1
    fi

    if [ "${skill_failed}" -ne 0 ]; then
        failed=1
    else
        checked=$((checked + 1))
        info "The ${skill} row names the same ai/upstream files as its '### ${skill}' section"
    fi
done < "${skills}"

[ "${failed}" -eq 0 ] || die "The skill registry in ${registry_file} does not match the ai/upstream files in ${rules_file}"

if [ "${checked}" -eq 0 ]; then
    success "No skill names an ai/upstream source"
else
    success "Every skill's ai/upstream sources in ${registry_file} match its section in ${rules_file}"
fi

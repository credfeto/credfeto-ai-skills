#!/bin/sh
# Checks that a pull request which changes a vendored skill also changes the rules recorded for it.
#
# Usage: check-vendored-skill-rules.sh <base-ref>
#
#   base-ref  the branch the pull request merges into, for example main; origin/<base-ref> must have been fetched
#
# Run from the root of a checkout that holds the pull request's commits and
# origin/<base-ref> (a full-depth checkout).
#
# A vendored skill is one with a "### <skill>" section in
# ai/local/upstream-sources.instructions.md, at the merge base or at HEAD. The
# section is the heading and every line up to the next "#", "##" or "###"
# heading, so a "####" sub-heading stays part of it. When
# ai/skills/<skill>/SKILL.md differs between the merge base and HEAD but the
# skill's section does not, the check fails with an annotation on the skill
# file, because a change to vendored text that the rules do not describe is
# lost the next time the skill is re-synced from upstream.
#
# Exempt, so the check passes without looking at any file:
#   - RECONCILE_ONLY=true, set from the reconcile-only pull request label;
#   - PR_AUTHOR set to agents-reconciler[bot] or skills-reconciler[bot], the
#     reconcile bots, which re-apply the recorded rules rather than change them.
#
# A "### " heading in the rules file must be a skill folder name (letters,
# digits, ".", "_" and "-" only), because it is used as a path and in an
# annotation.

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

[ "$#" -eq 1 ] || die "Usage: check-vendored-skill-rules.sh <base-ref>"
base="$1"
[ -n "${base}" ] || die "Base ref must not be empty"

rules_file="ai/local/upstream-sources.instructions.md"

if [ "${RECONCILE_ONLY:-}" = "true" ]; then
    success "Skipped: the pull request has the reconcile-only label"
    exit 0
fi

# Quoted patterns match literally, so [bot] is not a bracket expression here.
case "${PR_AUTHOR:-}" in
    "agents-reconciler[bot]" | "skills-reconciler[bot]")
        success "Skipped: the pull request was opened by ${PR_AUTHOR}"
        exit 0
        ;;
esac

merge_base=$(git merge-base "origin/${base}" HEAD) || die "Could not find the merge base of origin/${base} and HEAD"
changed=$(git diff --name-only --no-renames "${merge_base}" HEAD) || die "Could not list the files changed since ${merge_base}"

work=$(mktemp -d) || die "Could not create a temporary folder"
trap 'rm -rf "${work}"' EXIT
trap 'exit 1' HUP INT TERM

base_rules="${work}/base-rules"
head_rules="${work}/head-rules"
skills="${work}/skills"

# write_rules_at <rev> <file>: writes the rules file as it is at <rev> to <file>, or an empty file when it is absent there.
write_rules_at() {
    : > "$2"
    git cat-file -e "$1:${rules_file}" 2> /dev/null || return 0
    git show "$1:${rules_file}" > "$2"
}

write_rules_at "${merge_base}" "${base_rules}" || die "Could not read ${rules_file} at ${merge_base}"
write_rules_at HEAD "${head_rules}" || die "Could not read ${rules_file} at HEAD"

# Every line is compared without its trailing blanks or carriage return, so a heading matches however its line ends.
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

awk "${skill_names}" "${base_rules}" "${head_rules}" | sort -u > "${skills}" || die "Could not read the skill headings in ${rules_file}"

failed=0
checked=0
while IFS= read -r skill; do
    case "${skill}" in
        "" | *[!A-Za-z0-9._-]*)
            die "Heading '### ${skill}' in ${rules_file} is not a skill folder name (letters, digits, '.', '_' and '-' only)"
            ;;
    esac

    skill_file="ai/skills/${skill}/SKILL.md"
    printf '%s\n' "${changed}" | grep -Fxq -- "${skill_file}" || continue
    checked=$((checked + 1))

    base_section=$(awk -v name="${skill}" "${section_of}" "${base_rules}") || die "Could not read the ${skill} section at ${merge_base}"
    head_section=$(awk -v name="${skill}" "${section_of}" "${head_rules}") || die "Could not read the ${skill} section at HEAD"

    if [ "${base_section}" = "${head_section}" ]; then
        annotate_file_error "${skill_file}" "${skill_file} changed but its '### ${skill}' section in ${rules_file} did not; record the change in that section, or add the reconcile-only label if the pull request only re-applies the recorded rules"
        failed=1
    else
        info "${skill_file} changed together with its '### ${skill}' section"
    fi
done < "${skills}"

[ "${failed}" -eq 0 ] || die "A vendored skill changed without its section in ${rules_file}"

if [ "${checked}" -eq 0 ]; then
    success "No vendored skill changed"
else
    success "Every changed vendored skill has its section in ${rules_file} changed too"
fi

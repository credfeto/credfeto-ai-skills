#!/bin/sh
# Checks that no skill runs shell commands or raw git when it is loaded.
#
# Usage: check-no-shell-git.sh <directory>...
#
#   directory  a folder to search for SKILL.md files, for example ai/skills
#
# Claude Code runs every !`command` in a skill, and every fenced code block
# whose info string starts with ! (a ```! or ~~~! fence), as a shell command
# while it loads the skill, before any permission rule or hook can see the
# command, so a skill must never hold either. A ! that follows a backtick (as
# in `!`, the null-forgiving operator written as inline code) is plain text and
# passes, as does a fence with no info string or another one (```bash). The
# fence check matches any indentation and fence length on purpose, so it may
# also flag a ! fence nested in another block; such a line is never needed.
# A Bash grant in a skill's allowed-tools frontmatter (the key may be quoted)
# that could pre-approve raw git for the skill is refused, because agents run
# git only through the git MCP tools: a bare Bash, a Bash() whose specifier is
# empty or starts with a wildcard (Bash(*), Bash(:*)), a Bash() whose
# specifier names git as a word or as a path ending /git (Bash(git status:*),
# Bash(env git:*), Bash(/usr/bin/git:*)), and a Bash( that is never closed. A
# narrow grant for another command, such as Bash(npm test:*), passes.
# Fails, annotating every offending line, if either is found or if no
# SKILL.md file is found at all.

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

# GitHub Actions error annotation, so each problem is listed on the run summary.
annotate_error() {
    printf '::error::%s\n' "$*"
}

[ "$#" -ge 1 ] || die "Usage: check-no-shell-git.sh <directory>..."

for dir in "$@"; do
    [ -n "${dir}" ] || die "Directory to check must not be empty"
    [ -d "${dir}" ] || die "Directory to check not found: ${dir}"
done

results=$(mktemp) || die "Could not create a temporary file"
trap 'rm -f "${results}"' EXIT
trap 'exit 1' HUP INT TERM

# Each scanned file is reported as an S line and each problem as an H line, so an empty scan is told apart from a clean one.
# A newline in a file's path is written as \n, so every S and H record, and so every annotation, stays on one line. The
# path is joined by concatenation rather than gsub, whose handling of a backslash in the replacement differs between awks.
# Claude Code still reads frontmatter written with CRLF line endings, a UTF-8 byte order mark or trailing blanks on a
# --- fence, so each line is normalised first: a trailing carriage return is dropped, a byte order mark (written as
# octal escapes, which every awk reads) is dropped from the first line, and a fence may end in blanks. An annotation
# shows the normalised line.
# shellcheck disable=SC2016 # the backticks are literal characters to match, not command substitution
scan='
# raw_git <text>: whether text holds a Bash grant that could allow raw git. Each Bash(...) is checked and cut out in
# turn; a Bash word left over afterwards is a bare or unclosed grant.
function raw_git(text,    spec, command) {
    while (match(text, /Bash[ \t]*\([^)]*\)/)) {
        spec = substr(text, RSTART, RLENGTH)
        sub(/^Bash[ \t]*\(/, "", spec)
        sub(/\)$/, "", spec)
        sub(/^[ \t]+/, "", spec)
        command = spec
        sub(/:.*/, "", command)
        if (command ~ /^[ \t]*$/ || command ~ /^[*?]/ || spec ~ /(^|[^A-Za-z0-9_])git([^A-Za-z0-9_]|$)/) {
            return 1
        }
        text = substr(text, 1, RSTART - 1) " " substr(text, RSTART + RLENGTH)
    }
    return text ~ /(^|[^A-Za-z0-9_])Bash([^A-Za-z0-9_]|$)/
}
BEGIN {
    bom = "\357\273\277"
    quote = "\047"
    toolkey = "^[\"" quote "]?allowed-tools[\"" quote "]?[ \t]*:"
}
{ sub(/\r$/, "") }
FNR == 1 && index($0, bom) == 1 { $0 = substr($0, length(bom) + 1) }
FNR == 1 {
    count = split(FILENAME, parts, "\n")
    name = parts[1]
    for (i = 2; i <= count; i++) {
        name = name "\\n" parts[i]
    }
    print "S\t" name
    frontmatter = 0
    tools = 0
}
FNR == 1 && $0 ~ /^---[ \t]*$/ { frontmatter = 1; next }
frontmatter && $0 ~ /^---[ \t]*$/ { frontmatter = 0; tools = 0; next }
frontmatter {
    if ($0 ~ toolkey) {
        tools = 1
    } else if ($0 ~ /^[^ \t-]/) {
        tools = 0
    }
    if (tools && raw_git($0)) {
        print "H\t" name ":" FNR ": Bash grant that allows raw git in allowed-tools: " $0
    }
}
$0 ~ /(^|[^`])!`/ { print "H\t" name ":" FNR ": shell command run on load: " $0 }
$0 ~ /^[ \t]*(```+|~~~+)[ \t]*!/ { print "H\t" name ":" FNR ": shell block run on load: " $0 }
'

info "Checking skills for shell commands run on load and raw git in allowed-tools"

for dir in "$@"; do
    # find reads a leading - as an option, so such a folder is passed as a path.
    case "${dir}" in
        -*) dir="./${dir}" ;;
    esac
    find "${dir}" -type f -name SKILL.md -exec awk "${scan}" {} + >>"${results}" || die "Could not scan ${dir}"
done

grep -q '^S	' "${results}" || die "No SKILL.md found in: $*"

hits=$(grep '^H	' "${results}" | cut -f 2- | LC_ALL=C sort -u)

[ -n "${hits}" ] || {
    success "No skill runs a shell command on load or allows raw git"
    exit 0
}

printf '%s\n' "${hits}" | while IFS= read -r hit; do
    annotate_error "❌ ${hit}"
done

die "Found $(printf '%s\n' "${hits}" | wc -l | tr -d ' ') line(s) that run a shell command on load or allow raw git; use the git MCP tools (mcp__git__*) instead"

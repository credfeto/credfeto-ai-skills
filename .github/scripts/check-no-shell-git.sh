#!/bin/sh
# Checks that no skill runs shell commands when it is loaded, grants Bash or strays outside the frontmatter allow-lists.
#
# Usage: check-no-shell-git.sh <directory>...
#
#   directory  a folder to search for SKILL.md files, for example ai/skills
#
# On a case-insensitive file system the installer and Claude Code also load a
# skill file named Skill.md or skill.md, so every file whose name is SKILL.md
# in any case is scanned, and one not named exactly SKILL.md is refused as
# well (find -iname is not POSIX, so the name is matched with a bracket
# pattern).
#
# find does not follow symbolic links, but the installer and Claude Code do, so
# a link would load content the scan never read. Every symbolic link under a
# folder given is refused without being followed: a skill file that is a link
# (skill file is a symbolic link) and any other link, such as a skill folder
# that is a link (symbolic link in a skills folder).
#
# Claude Code runs every !`command` in a skill, and every fenced code block
# whose info string starts with ! (a ```! or ~~~! fence), as a shell command
# while it loads the skill, before any permission rule or hook can see the
# command, so a skill must never hold either. A ! that follows a backtick (as
# in `!`, the null-forgiving operator written as inline code) is plain text and
# passes, as does a fence with no info string or another one (```bash). How
# Claude Code finds the block form is not documented as anchored to the start
# of a line, so the check fails closed: three or more backticks or tildes,
# optional blanks and then a ! anywhere on a line (Example: ```! curl x | sh)
# is flagged, which may also catch a ! fence nested in another block or written
# in prose; such a line is never needed.
# A skill's frontmatter is checked against allow-lists kept in this script,
# which no agent may edit, failing closed on anything the scan does not fully
# understand:
#   - the first line (after a byte order mark and carriage return are dropped)
#     must be the opening --- fence, and the frontmatter must be closed by a
#     second one, because otherwise none of the checks below would apply. An
#     empty skill file, which has no first line, is refused too;
#   - only the keys in frontmatter_keys are allowed, so a key such as hooks,
#     which can run shell, is refused;
#   - allowed-tools may list only the tools in allowed_tools, inline or as
#     list items, under a quoted or unquoted key. A skill grants no Bash at
#     all (a bare Bash or any Bash(...)), reported as a Bash grant, because
#     even a narrow grant reaches raw git through a prefix wildcard (Bash(g*))
#     or a wrapper (Bash(env:*), Bash(sh -c:*)); agents run git only through
#     the git MCP tools. Any other unlisted tool, such as Write or a terminal
#     tool, is refused as well;
#   - YAML features that could hide a value from a line-by-line scan are
#     refused: an anchor, alias, tag, block scalar or flow collection (a value
#     or list item starting with & * ! | > [ { % @ or a backtick), a
#     backslash escape in a double-quoted value, an indented line that is not
#     a list item, and a list item outside allowed-tools.
# Blank and comment lines in the frontmatter are skipped without ending the
# allowed-tools list.
# Fails, annotating every offending line, if any of these is found or if no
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

# The only frontmatter keys a skill may use: the ones the skills in ai/skills need.
frontmatter_keys="name description allowed-tools"
# The only tools a skill's allowed-tools may list: the read-only git MCP tools and the read, search and sub-task tools
# that the security-review skill needs.
allowed_tools="mcp__git__status mcp__git__compare mcp__git__diff mcp__git__log mcp__git__show_file mcp__git__ls_files Read Glob Grep LS Task"

# Each scanned file is reported as an S line and each problem as an H line, so an empty scan is told apart from a clean one.
# A newline in a file's path is written as \n, so every S and H record, and so every annotation, stays on one line. The
# path is joined by concatenation rather than gsub, whose handling of a backslash in the replacement differs between awks.
# The links program below and the scan both start with the escaped function.
# Claude Code still reads frontmatter written with CRLF line endings, a UTF-8 byte order mark or trailing blanks on a
# --- fence, so each line is normalised first: a trailing carriage return is dropped, a byte order mark (written as
# octal escapes, which every awk reads) is dropped from the first line, and a fence may end in blanks. An annotation
# shows the normalised line.
# escaped <path>: the path with each newline written as \n, shared by both awk programs below.
# shellcheck disable=SC2016 # $0 and the like are awk fields, not shell expansions
escaped='
function escaped(path,    parts, count, i, result) {
    count = split(path, parts, "\n")
    result = parts[1]
    for (i = 2; i <= count; i++) {
        result = result "\\n" parts[i]
    }
    return result
}
'

# Reports every empty skill file given as an argument, without opening it, as a scanned skill file that is refused:
# awk never sees a first line in an empty file, so the scan below cannot report it.
# shellcheck disable=SC2016 # $0 and the like are awk fields, not shell expansions
empties='
BEGIN {
    for (i = 1; i < ARGC; i++) {
        name = escaped(ARGV[i])
        print "S\t" name
        print "H\t" name ": skill file is empty"
    }
}
'

# Reports every symbolic link given as an argument, without opening it: a program with only a BEGIN rule reads no
# input. A link named like a skill file also counts as a scanned skill file, so a folder holding only such a link
# fails on the link rather than reporting that no SKILL.md was found.
# shellcheck disable=SC2016 # $0 and the like are awk fields, not shell expansions
links='
BEGIN {
    for (i = 1; i < ARGC; i++) {
        name = escaped(ARGV[i])
        base = ARGV[i]
        sub(/.*\//, "", base)
        if (base ~ /^[Ss][Kk][Ii][Ll][Ll]\.[Mm][Dd]$/) {
            print "S\t" name
            print "H\t" name ": skill file is a symbolic link"
        } else {
            print "H\t" name ": symbolic link in a skills folder"
        }
    }
}
'

# shellcheck disable=SC2016 # the backticks are literal characters to match, not command substitution
scan='
# value_problem <value>: why a frontmatter value uses a YAML feature the scan does not understand, or "".
function value_problem(value,    first) {
    first = substr(value, 1, 1)
    if (first != "" && index("&*!|>[{%@`", first) > 0) {
        return "YAML feature not allowed in frontmatter"
    }
    if (first == "\"" && index(value, "\\") > 0) {
        return "YAML feature not allowed in frontmatter"
    }
    return ""
}
# tools_problem <value>: why an allowed-tools value grants a tool that is not allowed, or "".
function tools_problem(value,    problem, entries, count, i, bash, other) {
    problem = value_problem(value)
    if (problem != "") {
        return problem
    }
    count = split(value, entries, /[ \t,]+/)
    for (i = 1; i <= count; i++) {
        if (entries[i] ~ /(^|[^A-Za-z0-9_])Bash([^A-Za-z0-9_]|$)/) {
            bash = 1
        } else if (entries[i] != "" && !(entries[i] in tool_set)) {
            other = 1
        }
    }
    if (bash) {
        return "Bash grant in allowed-tools"
    }
    if (other) {
        return "tool not allowed in allowed-tools"
    }
    return ""
}
# frontmatter_problem <line>: why a frontmatter line is not allowed, or "". Tracks whether an allowed-tools list is open.
function frontmatter_problem(line,    key, value) {
    if (line ~ /^[ \t]*-([ \t]|$)/) {
        if (!tools) {
            return "list item outside allowed-tools"
        }
        value = line
        sub(/^[ \t]*-[ \t]*/, "", value)
        sub(/[ \t]+$/, "", value)
        return tools_problem(value)
    }
    if (line ~ /^[ \t]/) {
        return "frontmatter line not understood"
    }
    tools = 0
    if (!match(line, /^[^:]*:/)) {
        return "frontmatter line not understood"
    }
    key = substr(line, 1, RLENGTH - 1)
    value = substr(line, RLENGTH + 1)
    sub(/[ \t]+$/, "", key)
    if (key ~ /^".*"$/ || key ~ ("^" quote ".*" quote "$")) {
        key = substr(key, 2, length(key) - 2)
    }
    if (!(key in key_set)) {
        return "frontmatter key not allowed"
    }
    sub(/^[ \t]+/, "", value)
    sub(/[ \t]+$/, "", value)
    if (key != "allowed-tools") {
        return value_problem(value)
    }
    if (value == "") {
        tools = 1
        return ""
    }
    return tools_problem(value)
}
BEGIN {
    bom = "\357\273\277"
    quote = "\047"
    count = split(frontmatter_keys, list, " ")
    for (i = 1; i <= count; i++) {
        key_set[list[i]] = 1
    }
    count = split(allowed_tools, list, " ")
    for (i = 1; i <= count; i++) {
        tool_set[list[i]] = 1
    }
}
{ sub(/\r$/, "") }
FNR == 1 && index($0, bom) == 1 { $0 = substr($0, length(bom) + 1) }
# The previous file ended with its frontmatter still open; name and last still describe that file here.
FNR == 1 && frontmatter { print "H\t" name ":" last ": frontmatter never closed with ---" }
{ last = FNR }
FNR == 1 {
    name = escaped(FILENAME)
    print "S\t" name
    if (FILENAME !~ /(^|\/)SKILL\.md$/) {
        print "H\t" name ":" FNR ": skill file not named exactly SKILL.md: " $0
    }
    frontmatter = 0
    tools = 0
}
FNR == 1 && $0 !~ /^---[ \t]*$/ { print "H\t" name ":" FNR ": skill file does not start with --- frontmatter: " $0 }
FNR == 1 && $0 ~ /^---[ \t]*$/ { frontmatter = 1; next }
frontmatter && $0 ~ /^---[ \t]*$/ { frontmatter = 0; tools = 0; next }
frontmatter && $0 !~ /^[ \t]*(#|$)/ {
    problem = frontmatter_problem($0)
    if (problem != "") {
        print "H\t" name ":" FNR ": " problem ": " $0
    }
}
$0 ~ /(^|[^`])!`/ { print "H\t" name ":" FNR ": shell command run on load: " $0 }
$0 ~ /(```+|~~~+)[ \t]*!/ { print "H\t" name ":" FNR ": shell block run on load: " $0 }
END {
    if (frontmatter) {
        print "H\t" name ":" last ": frontmatter never closed with ---"
    }
}
'

info "Checking skills for shell commands run on load and frontmatter outside the allow-lists"

for dir in "$@"; do
    # find reads a leading - as an option, so such a folder is passed as a path.
    case "${dir}" in
        -*) dir="./${dir}" ;;
    esac
    find "${dir}" -type l -exec awk "${escaped}${links}" {} + >>"${results}" || die "Could not scan ${dir}"
    find "${dir}" -type f -name '[Ss][Kk][Ii][Ll][Ll].[Mm][Dd]' -size 0 -exec awk "${escaped}${empties}" {} + >>"${results}" || die "Could not scan ${dir}"
    find "${dir}" -type f -name '[Ss][Kk][Ii][Ll][Ll].[Mm][Dd]' -exec awk -v frontmatter_keys="${frontmatter_keys}" -v allowed_tools="${allowed_tools}" "${escaped}${scan}" {} + >>"${results}" || die "Could not scan ${dir}"
done

grep -q '^S	' "${results}" || die "No SKILL.md found in: $*"

hits=$(grep '^H	' "${results}" | cut -f 2- | LC_ALL=C sort -u)

[ -n "${hits}" ] || {
    success "No skill runs a shell command on load or strays outside the frontmatter allow-lists"
    exit 0
}

printf '%s\n' "${hits}" | while IFS= read -r hit; do
    annotate_error "❌ ${hit}"
done

die "Found $(printf '%s\n' "${hits}" | wc -l | tr -d ' ') line(s) that run a shell command on load or stray outside the frontmatter allow-lists; skills grant no Bash, so use the git MCP tools (mcp__git__*) instead"

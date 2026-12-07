#!/bin/sh
# Decides whether a reconcile patch may be applied to the checked-out branch.
#
# Usage: check-base-commit.sh <expected-head> <patch-directory>
#
#   expected-head    full SHA of the commit the patch was made from
#   patch-directory  folder the patch artifact was downloaded to
#
# Passes when HEAD is the expected commit. When the branch has moved on
# since the agent job checked it out (an unrelated push landed while the
# agent ran), it still passes only if all of these hold:
#   - the expected commit is an ancestor of HEAD, so the branch was not
#     rewritten;
#   - no commit since then changed a file the patch touches;
#   - the patch applies cleanly to HEAD (git apply --check).
# An empty patch changes nothing, so it passes whenever the history check does.
# Anything else fails, so a patch is never applied over changes to its own
# files. apply-reconcile-patch still validates every file the patch changes.
#
# The checkout may be shallow, so the history is deepened from origin until
# the expected commit is found. File names reported come from the branch's
# own history, never from the untrusted patch.

if [ "$#" -ne 2 ]; then
    echo "Usage: $0 <expected-head> <patch-directory>" >&2
    exit 2
fi

expected="$1"
patch_directory="$2"

fail() {
    echo "::error::❌ $1"
    exit 1
}

case "${expected}" in
    "") fail "expected-head is not set" ;;
    *[!0-9a-f]*) fail "expected-head is not a commit SHA" ;;
esac

branch="${GITHUB_REF_NAME:-HEAD}"
actual=$(git rev-parse HEAD) || fail "could not read HEAD"

if [ "${actual}" = "${expected}" ]; then
    echo "✅ ${branch} is at ${expected}"
    exit 0
fi

echo "ℹ️ ${branch} is at ${actual}, not ${expected} where the patch was made; checking whether the patch can still apply"

attempt=0
while ! git cat-file -e "${expected}^{commit}" 2>/dev/null; do
    attempt=$((attempt + 1))
    if [ "${attempt}" -gt 5 ] || [ "$(git rev-parse --is-shallow-repository)" != "true" ]; then
        fail "${branch} is at ${actual}, and ${expected} where the patch was made is not in its history"
    fi

    git fetch --quiet --no-tags --deepen=100 origin "${branch}" || fail "could not fetch more of ${branch}'s history"
done

if ! git merge-base --is-ancestor "${expected}" "${actual}"; then
    fail "${branch} is at ${actual}, which does not descend from ${expected} where the patch was made (history rewritten?)"
fi

set -- "${patch_directory}"/*
if [ "$#" -ne 1 ] || [ ! -f "$1" ]; then
    fail "the patch artifact must hold exactly one regular file"
fi
patch="$1"

if [ ! -s "${patch}" ]; then
    echo "✅ ${branch} moved on from ${expected} to ${actual}, but the patch is empty"
    exit 0
fi

changed=$(mktemp) || fail "could not create a temporary file"
touched=$(mktemp) || fail "could not create a temporary file"
trap 'rm -f "${changed}" "${touched}"' EXIT

git diff --name-only --no-renames "${expected}" "${actual}" > "${changed}" \
    || fail "could not list the files changed since ${expected}"
git apply --numstat "${patch}" > "${touched}" \
    || fail "the patch could not be read"

overlap=0
while IFS= read -r file; do
    if cut -f 3- "${touched}" | grep -q -x -F -e "${file}"; then
        echo "::error::❌ ${file} changed on ${branch} since ${expected}, and the patch changes it too"
        overlap=$((overlap + 1))
    fi
done < "${changed}"

if [ "${overlap}" -gt 0 ]; then
    fail "${overlap} file(s) the patch changes have changed on ${branch} since it was made"
fi

if ! git apply --check "${patch}" 2>/dev/null; then
    fail "the patch does not apply cleanly to ${branch} at ${actual}"
fi

echo "::notice::✅ ${branch} moved on from ${expected} to ${actual}, but none of the files the patch changes did; applying it there"

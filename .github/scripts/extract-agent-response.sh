#!/bin/sh
# Extracts a reconcile agent's result and its reconciled-names response from
# the stream that claude -p --output-format stream-json --verbose writes.
#
# Usage: extract-agent-response.sh <stream-file> <result-file> <response-file>
#
#   stream-file    one JSON event per line, as claude wrote it
#   result-file    written with the session's final result event (one JSON
#                  object holding .result and .permission_denials), or empty
#   response-file  written with the agent's response that holds the
#                  RECONCILED-BEGIN block, or its final response if none does
#
# Only the agent's own messages count: sub-agent messages (those with a
# parent_tool_use_id) are skipped. The response is the last of the agent's
# messages with a line that is exactly RECONCILED-BEGIN, so a trailing message
# the agent writes after a late sub-agent notification ("nothing left to wait
# for") does not hide the block it has already written. Lines that are not
# JSON are ignored. Always exits 0; a missing block is for
# check-reconciled-names.sh to report.

if [ "$#" -ne 3 ]; then
    echo "Usage: $0 <stream-file> <result-file> <response-file>" >&2
    exit 2
fi

stream="$1"
result="$2"
response="$3"

jq -R -c 'fromjson? | objects | select(.type == "result")' "${stream}" 2>/dev/null | tail -n 1 > "${result}" \
    || : > "${result}"

jq -R -r -s '
  [split("\n")[] | fromjson? | objects] as $events
  | ([$events[]
      | select(.type == "assistant" and (.parent_tool_use_id // null) == null)
      | {id: (.message.id // ""),
         text: ([.message.content[]? | select(.type == "text") | .text] | join("\n"))}
      | select(.text != "")]
     | reduce .[] as $m ([];
         if length > 0 and $m.id != "" and .[-1].id == $m.id
         then .[-1].text += "\n" + $m.text
         else . + [$m]
         end)
     | map(.text
           | select(split("\n") | any(.[]; gsub("^\\s+|\\s+$"; "") == "RECONCILED-BEGIN")))
     | last)
    // ([$events[] | select(.type == "result") | .result // empty] | last)
    // empty
' "${stream}" > "${response}" 2>/dev/null || : > "${response}"

exit 0

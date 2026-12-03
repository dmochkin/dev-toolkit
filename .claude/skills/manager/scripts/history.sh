#!/bin/bash
# Answers the daily run's questions about earlier runs, from every earlier file, so the model
# never reads the whole history itself. Nothing is stored: the answer is worked out again
# each time from management/recommendations/ and management/discarded-rules.md.
#
#   bash .claude/skills/manager/scripts/history.sh rejected       struck-through items
#   bash .claude/skills/manager/scripts/history.sh questions      answered and dismissed questions
#   bash .claude/skills/manager/scripts/history.sh collected      source files already collected
#   bash .claude/skills/manager/scripts/history.sh old-wordings   old wordings of changed or removed rules
#
# Prints tab-separated lines, one per id or file (the newest file wins for an id):
#   rejected   <id>  <text>
#   answered   <id>  <question>  <answer>
#   dismissed  <id>  <question>
#   collected  <project>/<file>
#   old        <rule id>  <old wording>
# Only files from before today count; today's file is this run's own.

set -uo pipefail
source "$(dirname "$0")/lib.sh"

what="${1:-}"
discarded_file="$toolkit_dir/management/discarded-rules.md"

file_date() { basename "$1" | grep -oE '^[0-9]{4}-[0-9]{2}-[0-9]{2}'; }

# Every recommendation file from before today, oldest first.
earlier_files() {
  local file
  for file in "$recommendations_dir"/*.md; do
    [ -f "$file" ] || continue
    [[ "$(file_date "$file")" < "$today" ]] && echo "$file"
  done
}

# One record per checkbox line with an id, from oldest to newest:
# ticked, id, struck, text, answer.
checkbox_records() {
  local file
  while IFS= read -r file; do
    awk '
      function flush() {
        if (pending != "") print pending "\t" answer
        pending = ""; answer = ""
      }
      /^- \[[ xX]\] / {
        flush()
        rest = substr($0, 7)
        ticked = (substr($0, 4, 1) != " ") ? "x" : "-"
        struck = (index(rest, "~~") > 0) ? "struck" : "-"
        gsub(/~~/, "", rest)
        if (!match(rest, /^[IQ]-[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-[0-9]+/)) next
        id = substr(rest, 1, RLENGTH)
        text = substr(rest, RLENGTH + 1)
        sub(/^[[:space:]]*(·[[:space:]]*)?/, "", text)
        pending = ticked "\t" id "\t" struck "\t" text
        next
      }
      pending != "" && /^[[:space:]]+Answer:/ {
        answer = $0
        sub(/^[[:space:]]+Answer:[[:space:]]*/, "", answer)
        sub(/[[:space:]]+$/, "", answer)
        flush()
        next
      }
      { flush() }
      END { flush() }
    ' "$file"
  done < <(earlier_files)
}

# Keeps the last line per key (the first field after the kind), in first-seen order.
newest_per_id() {
  awk -F '\t' '{ if (!($2 in line)) order[++n] = $2; line[$2] = $0 } END { for (i = 1; i <= n; i++) print line[order[i]] }'
}

case "$what" in
  rejected)
    checkbox_records | awk -F '\t' '$2 ~ /^I-/ { if ($3 == "struck") print "rejected\t" $2 "\t" $4; else print "open\t" $2 "\t" $4 }' \
      | newest_per_id | grep '^rejected' ;;
  questions)
    checkbox_records | awk -F '\t' '$2 ~ /^Q-/ {
        if ($3 == "struck") print "dismissed\t" $2 "\t" $4
        else if ($1 == "x" && $5 != "") print "answered\t" $2 "\t" $4 "\t" $5
        else print "open\t" $2 "\t" $4
      }' | newest_per_id | grep -E '^(answered|dismissed)' ;;
  collected)
    # Each daily file lists the source files it read under "## Collected".
    while IFS= read -r file; do
      awk '
        /^## / { inside = ($0 == "## Collected"); next }
        inside && /^- / { sub(/^- /, ""); sub(/[[:space:]]+$/, ""); print "collected\t" $0 }
      ' "$file"
    done < <(earlier_files) | sort -u ;;
  old-wordings)
    [ -f "$discarded_file" ] || exit 0
    awk -F '|' '
      $0 == "## Discarded" { inside = 1; next }
      inside && /^## / { exit }
      inside && /^\| / && !/^\| (Id|---) / {
        id = $2; old = $5
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", id); gsub(/^[[:space:]]+|[[:space:]]+$/, "", old)
        print "old\t" id "\t" old
      }
    ' "$discarded_file" ;;
  *)
    echo "Usage: history.sh rejected|questions|collected|old-wordings" >&2
    exit 2 ;;
esac
exit 0

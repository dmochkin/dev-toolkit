#!/bin/bash
# Works out, from the files and git alone, what today's daily run must apply, carry over and
# answer. Nothing is marked in any file, so a rerun gives the same answer.
#
#   bash .claude/skills/manager/scripts/carry-over.sh
#
# Reads only the latest recommendations file from before today, plus the weekly files from
# after it (for their questions). Every item and question has a stable id:
#   - [ ] I-2026-12-01-03 · <item text>
#   - [ ] Q-2026-12-01-01 · <question>
#     Answer: <the user's answer>
# An item is applied when a commit message on main holds "Manager-Item: <id>" (anywhere, so a
# squash merge still counts), and waits for the user's merge when it is only on this run's
# branch.
#
# Prints one tab-separated line per entry:
#   source    <file>
#   apply     <id>  <text>           ticked, not committed yet: apply it now
#   waiting   <id>  <text>           ticked, committed on the open manager branch
#   applied   <id>  <text>           ticked, committed on main
#   carry     <id>  <text>           not ticked: carry it into today's file, same id
#   rejected  <id>  <text>           struck through: never offer it again
#   answer    <id>  <question>  <answer>   ticked with an answer: act on it now
#   answered  <id>  <question>  <answer>   ticked with an answer, already acted on (trailer)
#   dismissed <id>  <question>       struck through
#   no-id     <line>                 a checkbox line without an id: ask the user about it

set -uo pipefail
source "$(dirname "$0")/lib.sh"

file_date() { basename "$1" | grep -oE '^[0-9]{4}-[0-9]{2}-[0-9]{2}'; }

latest_daily=""
for file in "$recommendations_dir"/*-recommendations.md; do
  [ -f "$file" ] || continue
  [[ "$(file_date "$file")" < "$today" ]] && latest_daily="$file"
done
latest_daily_date=""
[ -n "$latest_daily" ] && latest_daily_date=$(file_date "$latest_daily")

sources=()
[ -n "$latest_daily" ] && sources+=("$latest_daily")
for file in "$recommendations_dir"/*-subscription-check.md "$recommendations_dir"/*-release-check.md; do
  [ -f "$file" ] || continue
  date=$(file_date "$file")
  if [[ "$date" > "$latest_daily_date" ]] && ! [[ "$date" > "$today" ]]; then
    sources+=("$file")
  fi
done

# The whole message, not only its trailer block: a squash merge folds several commits into
# one message, and only its last lines count as trailers.
trailer_ids() {
  git -C "$toolkit_dir" log "$1" --format=%B 2>/dev/null \
    | grep -oE "$ITEM_TRAILER:[[:space:]]*[IQ]-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]+" \
    | grep -oE '[IQ]-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]+'
}
ids_on_main=$(trailer_ids main)
ids_on_branch=$(trailer_ids main..HEAD)
has_id() { grep -qxF -- "$2" <<<"$1"; }

for file in "${sources[@]}"; do
  printf 'source\t%s\n' "$(basename "$file")"
  # One record per checkbox line: ticked, id, struck, text, answer (from the next line).
  awk '
    function flush() {
      if (pending != "") print pending "\t" answer
      pending = ""; answer = ""
    }
    /^- \[[ xX]\] / {
      flush()
      line = $0
      ticked = (substr(line, 4, 1) != " ") ? "x" : "-"
      rest = substr(line, 7)
      struck = (index(rest, "~~") > 0) ? "struck" : "-"
      gsub(/~~/, "", rest)
      if (match(rest, /^[IQ]-[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-[0-9]+/)) {
        id = substr(rest, 1, RLENGTH)
        text = substr(rest, RLENGTH + 1)
        sub(/^[[:space:]]*(·[[:space:]]*)?/, "", text)
      } else {
        id = "-"; text = line
      }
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
  ' "$file" | while IFS=$'\t' read -r ticked id struck text answer; do
    if [ "$id" = "-" ]; then
      printf 'no-id\t%s\n' "$text"
      continue
    fi
    case "$id" in
      I-*)
        if [ "$struck" = struck ]; then kind=rejected
        elif [ "$ticked" = "-" ]; then kind=carry
        elif has_id "$ids_on_main" "$id"; then kind=applied
        elif has_id "$ids_on_branch" "$id"; then kind=waiting
        else kind=apply
        fi
        printf '%s\t%s\t%s\n' "$kind" "$id" "$text" ;;
      Q-*)
        if [ "$struck" = struck ]; then
          printf 'dismissed\t%s\t%s\n' "$id" "$text"
        elif [ "$ticked" = "x" ] && [ -n "$answer" ]; then
          if has_id "$ids_on_main" "$id" || has_id "$ids_on_branch" "$id"; then kind=answered; else kind=answer; fi
          printf '%s\t%s\t%s\t%s\n' "$kind" "$id" "$text" "$answer"
        else
          printf 'carry\t%s\t%s\n' "$id" "$text"
        fi ;;
    esac
  done
done

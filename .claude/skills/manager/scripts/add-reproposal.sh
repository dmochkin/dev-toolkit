#!/bin/bash
# Records that a project proposed a discarded rule again. The "Re-proposals" table of
# management/discarded-rules.md is a set: one row per rule, project and source date, so a
# rerun, or a project whose distribution was skipped, never counts twice.
#
#   bash .claude/skills/manager/scripts/add-reproposal.sh <rule id> <project> <source date>
#
# The source date is the date of the daily review or retro that proposed it (YYYY-MM-DD).
# Prints "added" or "already recorded", then "<id>: proposed again <n> times".

set -uo pipefail
source "$(dirname "$0")/lib.sh"

rule_id="${1:-}" project="${2:-}" source_date="${3:-}"
usage="Usage: add-reproposal.sh <rule id, e.g. CS-07> <project> <source date YYYY-MM-DD>"
grep -qE '^(CS|UD)-[0-9]+$' <<<"$rule_id" || { echo "$usage" >&2; exit 2; }
grep -qE '^[A-Za-z0-9._-]+$' <<<"$project" || { echo "$usage" >&2; exit 2; }
grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' <<<"$source_date" || { echo "$usage" >&2; exit 2; }

discarded_file="$toolkit_dir/management/discarded-rules.md"

# Prints the rows of one "## <heading>" table, without its header and separator lines.
table_rows() {
  awk -v heading="## $1" '
    $0 == heading { inside = 1; next }
    inside && /^## / { exit }
    inside && /^\| / && !/^\| (Id|---) / { print }
  ' "$discarded_file"
}

if ! table_rows "Discarded" | grep -qE "^\| $rule_id \|"; then
  echo "$rule_id is not in the Discarded table, so it is not a discarded rule." >&2
  exit 1
fi

row="| $rule_id | $project | $source_date |"
if table_rows "Re-proposals" | grep -qxF -- "$row"; then
  echo "already recorded"
else
  # The Re-proposals table is the last thing in the file.
  [ -z "$(tail -c 1 "$discarded_file")" ] || echo >> "$discarded_file"
  echo "$row" >> "$discarded_file"
  echo "added"
fi
count=$(table_rows "Re-proposals" | grep -cE "^\| $rule_id \|")
echo "$rule_id: proposed again $count times"

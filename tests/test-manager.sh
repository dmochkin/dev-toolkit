#!/bin/bash
# Tests for the dev-toolkit manager: its skill text, its guard hook and its scripts.
# Runs against throwaway folders; your real ~/Developer and ~/.claude are never touched.
#
#   bash tests/test-manager.sh   (from dev-toolkit)

repo="$(cd "$(dirname "$0")/.." && pwd)"
skill="$repo/.claude/skills/manager/SKILL.md"

passed=0
failed=0

check() {
  local description="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "FAIL: $description (expected '$expected', got '$actual')"
  fi
}

# Prints the text of one "### <number> ..." section of the skill.
skill_section() {
  awk -v heading="### $1 " '
    index($0, heading) == 1 { inside = 1; next }
    inside && /^##/ { exit }
    inside { print }
  ' "$skill"
}

# Prints the line number of the first line in the input that matches the pattern.
line_of() { grep -n -m 1 -E -- "$1" | cut -d: -f1; }

echo "== skill: subscription check stops in a safe order"
stop_steps=$(skill_section 3.1 | sed -n '/do these in this order/,$p')
file_step=$(line_of '^1\. Write the subscription-check file' <<<"$stop_steps")
notify_step=$(line_of '^2\. Send the notification' <<<"$stop_steps")
stop_step=$(line_of '^3\. Write `management/STOP.md` last' <<<"$stop_steps")
check "3.1 writes the file first" 1 "$([ -n "$file_step" ] && echo 1)"
check "3.1 notifies after the file" yes "$([ -n "$notify_step" ] && [ "$notify_step" -gt "$file_step" ] && echo yes)"
check "3.1 writes STOP.md after the notification" yes "$([ -n "$stop_step" ] && [ "$stop_step" -gt "$notify_step" ] && echo yes)"
check "STOP.md is git-ignored" yes "$(git -C "$repo" check-ignore -q management/STOP.md && echo yes || echo no)"

echo "== rules: stable ids"
# Prints the ids a rules file gives its rules ("- CS-05:" items, "## UD-02." headings).
ids_in() { grep -oE '^(- [A-Z]{2}-[0-9]+:|## [A-Z]{2}-[0-9]+\.)' "$1" | grep -oE '[A-Z]{2}-[0-9]+'; }
next_free_number() { grep -oE '^Next free id: [A-Z]{2}-[0-9]+' "$1" | grep -oE '[0-9]+$' | sed 's/^0*//'; }
discarded="$repo/management/discarded-rules.md"
for rules_file in "$repo/rules/coding-style.md" "$repo/rules/user-decisions.md"; do
  name=$(basename "$rules_file")
  ids=$(ids_in "$rules_file")
  check "$name: every rule has an id" yes "$([ -n "$ids" ] && echo yes || echo no)"
  check "$name: no id used twice" "" "$(sort <<<"$ids" | uniq -d)"
  highest=$(grep -oE '[0-9]+$' <<<"$ids" | sed 's/^0*//' | sort -n | tail -n 1)
  check "$name: next free id is above every id" yes "$([ "$(next_free_number "$rules_file")" -gt "$highest" ] && echo yes || echo no)"
  deleted_ids=$(awk -F'|' -v file="$name" '$4 ~ file && $6 ~ /deleted/ { gsub(/ /, "", $2); print $2 }' "$discarded")
  reused=$(comm -12 <(sort <<<"$deleted_ids") <(sort <<<"$ids"))
  check "$name: no deleted id is reused" "" "$reused"
done
check "discarded list is keyed by id" yes "$(grep -q '^| Id | Date and time | File | Old wording | New wording |' "$discarded" && echo yes || echo no)"
check "re-proposals are a set of rows" yes "$(grep -q '^| Id | Project | Source date |' "$discarded" && echo yes || echo no)"
check "skill distributes by plain overwrite" yes "$(skill_section 2.5 | grep -q 'A plain overwrite, never a merge' && echo yes || echo no)"
check "skill no longer collects local additions" no "$(grep -qi 'local additions:' "$skill" && echo yes || echo no)"

echo
echo "Passed: $passed  Failed: $failed"
[ "$failed" -eq 0 ]

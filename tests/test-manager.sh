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

echo
echo "Passed: $passed  Failed: $failed"
[ "$failed" -eq 0 ]

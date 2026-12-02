#!/bin/bash
# Pauses agent work in the current project. Agents run this when they wrap up.
# Usage: bash ~/.claude/agent-kit/pause.sh "reason"
#
# The pause lasts until the user answers "go" / "continue", or the night auto-resume
# lifts it after the usage limit has reset.

source "$HOME/.claude/agent-kit/lib/common.sh"

reason="${1:-wrap-up}"

if ! project_uses_agent_kit; then
  echo "Not an agent kit project (no .agent folder in ${CLAUDE_PROJECT_DIR:-unknown folder}). Nothing paused."
  exit 1
fi

# Resume no earlier than the next reset of the window that caused the wrap-up.
resume_after=$(jq -r '
  [ .five_hour_resets_at, .seven_day_resets_at ] as $resets
  | [ .five_hour_percent, .seven_day_percent ] as $percents
  | if ($percents[1] // 0) > ($percents[0] // 0) then $resets[1] else $resets[0] end
  | select(type == "number")
' "$USAGE_STATE_FILE" 2>/dev/null)

pause_project "$reason" "$resume_after"

open_questions=$(count_open_questions)
send_notification "Agent kit paused" "$(basename "$CLAUDE_PROJECT_DIR"): $reason. Open questions: $open_questions." "Agent kit: work paused. Open questions: $open_questions."

if [ -n "$resume_after" ]; then
  echo "Paused: $reason. Earliest auto-resume: $(format_time "$resume_after") (only between ${NIGHT_RESUME_START_HOUR}:00 and ${NIGHT_RESUME_END_HOUR}:00)."
else
  echo "Paused: $reason. No reset time known; only the user can resume."
fi

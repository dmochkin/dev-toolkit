#!/bin/bash
# Notification and Stop hook, in projects that use the agent kit.
#
# Tells the user (Mac, and phone if ntfy is set up) when an agent needs them:
#   - Notification: Claude Code is waiting for a permission answer or for input
#   - Stop: an agent finished its turn while work is paused or questions are open
# Pauses themselves notify from the usage gate and pause.sh.

source "$HOME/.claude/agent-kit/lib/common.sh"

project_uses_agent_kit || exit 0

hook_input=$(cat)
event_name=$(jq -r '.hook_event_name // ""' <<<"$hook_input")
project_name=$(basename "$CLAUDE_PROJECT_DIR")
open_questions=$(count_open_questions)

case "$event_name" in
  Notification)
    message=$(jq -r '.message // "Claude needs your attention"' <<<"$hook_input")
    send_notification "Agent kit: $project_name" "$message" "Agent kit: an agent is waiting for you."
    ;;
  Stop)
    if project_is_paused; then
      send_notification "Agent kit: $project_name" "Stopped, work paused ($(paused_reason)). Open questions: $open_questions." "Agent kit: agent stopped, work paused. Open questions: $open_questions."
    elif [ "$open_questions" -gt 0 ]; then
      send_notification "Agent kit: $project_name" "Stopped with $open_questions open questions." "Agent kit: agent stopped. Open questions: $open_questions."
    fi
    ;;
esac

exit 0

#!/bin/bash
# PreToolUse hook for every tool, in projects that use the agent kit (have an .agent folder)
# and in dev-toolkit, where the manager runs.
#
# Keeps automated work under 80% of the plan's 5-hour and weekly limits, so at least
# 20% stays free for the user's own use:
#   - no fresh usage reading       -> refuse, and tell the agent to read usage first
#   - extra usage on or unknown    -> refuse everything (it could cost money)
#   - 80% or more                  -> pause the project and refuse everything
#   - 78% or more                  -> allow, but tell the agent to wrap up and pause
#   - project paused               -> refuse until the user (or the night resume) lifts it
# dev-toolkit has no .agent folder and is never paused: there the gate only refuses.

source "$HOME/.claude/agent-kit/lib/common.sh"

# The dev-toolkit manager writes this file when something moved outside the subscription.
# Every tool call in every session is refused until the user deletes it.
stop_file="$DEV_TOOLKIT_DIR/management/STOP.md"
if [ -f "$stop_file" ]; then
  deny_tool_call "Agent kit: all work is stopped: $stop_file exists. Tell the user to read it. Only the user deletes it."
fi

if project_uses_agent_kit; then
  gated_session=kit_project
elif session_is_dev_toolkit; then
  gated_session=dev_toolkit
else
  exit 0
fi
session_name=$(basename "$CLAUDE_PROJECT_DIR")

hook_input=$(cat)
tool_name=$(jq -r '.tool_name // ""' <<<"$hook_input")
file_path=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$hook_input")
command_text=$(jq -r '.tool_input.command // ""' <<<"$hook_input")

# These stay allowed even while paused: reading usage, loading tools, setting a wake-up,
# writing the plan and questions in .agent/, and the pause script itself.
case "$tool_name" in
  "$USAGE_TOOL_NAME"|ToolSearch|ScheduleWakeup|CronCreate|CronList|CronDelete)
    exit 0 ;;
  Read|Write|Edit|MultiEdit)
    # Resolved first, so .agent/../src/app.py is not taken for a file in .agent/.
    real_agent_folder="$(resolve_path "$CLAUDE_PROJECT_DIR/.agent" /)/"
    if [ -n "$file_path" ]; then
      case "$(resolve_path "$file_path" "$CLAUDE_PROJECT_DIR")" in "$real_agent_folder"*) exit 0 ;; esac
    fi ;;
  Bash)
    [ "$command_text" = "bash ~/.claude/agent-kit/pause.sh" ] && exit 0
    case "$command_text" in "bash ~/.claude/agent-kit/pause.sh "*) exit 0 ;; esac ;;
esac

read_usage_first="Call $USAGE_TOOL_NAME (load it with ToolSearch if needed), then retry. The agent kit saves the reading automatically."

if project_is_paused; then
  deny_tool_call "Agent kit: work on this project is paused ($(paused_reason)). Do not retry. Tell the user what is waiting and list the open questions from .agent/questions.md. Only the user can resume by answering 'go' or 'continue', or the night auto-resume."
fi

usage_percent=$(current_usage_percent)
if [ "$usage_percent" = "unknown" ]; then
  deny_tool_call "Agent kit: plan usage is unknown or the reading is older than $((USAGE_READING_MAX_AGE_SECONDS / 60)) minutes. $read_usage_first"
fi

if ! extra_usage_is_off; then
  if [ "$gated_session" = dev_toolkit ]; then
    send_notification "Agent kit stopped" "Extra usage looks switched on. Agents stopped in $session_name." "Agent kit: work stopped, extra usage looks switched on."
    deny_tool_call "Agent kit: extra usage is switched on or unknown, so work could be billed beyond the subscription. Tell the user and stop."
  fi
  pause_project "extra usage is switched on or unknown, work could be billed"
  send_notification "Agent kit paused" "Extra usage looks switched on. Agents stopped in $session_name." "Agent kit: work paused, extra usage looks switched on."
  deny_tool_call "Agent kit: extra usage is switched on or unknown, so work could be billed beyond the subscription. Work is paused. Tell the user and stop."
fi

if [ "$usage_percent" -ge "$HARD_STOP_AT_PERCENT" ]; then
  reset_time=$(reset_time_of_full_window)
  if [ "$gated_session" = dev_toolkit ]; then
    deny_tool_call "Agent kit: plan usage is ${usage_percent}%, at or over the ${HARD_STOP_AT_PERCENT}% hard stop, until $(format_time "$reset_time"). Tell the user and stop."
  fi
  pause_project "plan usage reached ${usage_percent}%" "$reset_time"
  send_notification "Agent kit paused" "Usage ${usage_percent}% in $session_name. Resets $(format_time "$reset_time")." "Agent kit: work paused at ${usage_percent}% usage."
  deny_tool_call "Agent kit: plan usage is ${usage_percent}%, at or over the ${HARD_STOP_AT_PERCENT}% hard stop. Work is paused until $(format_time "$reset_time"). Write any unsaved plan to .agent/plans/, set a one-time wake-up for the reset time that sends exactly '$AUTO_RESUME_MESSAGE', tell the user, list open questions, and stop."
fi

case "$tool_name" in
  Bash|Write|Edit|MultiEdit|NotebookEdit) changes_something=true ;;
  *) changes_something=false ;;
esac
if [ "$changes_something" = true ] && [ "$usage_percent" -ge "$STRICT_CHECK_ABOVE_PERCENT" ]; then
  if [ "$(current_usage_percent "$STRICT_USAGE_READING_MAX_AGE_SECONDS")" = "unknown" ]; then
    deny_tool_call "Agent kit: usage is ${usage_percent}%, so file edits and commands need a reading from the last $((STRICT_USAGE_READING_MAX_AGE_SECONDS / 60)) minutes. $read_usage_first"
  fi
fi

if [ "$usage_percent" -ge "$WRAP_UP_AT_PERCENT" ] && [ "$gated_session" = dev_toolkit ]; then
  allow_with_note "Agent kit: plan usage is ${usage_percent}% (wrap-up starts at ${WRAP_UP_AT_PERCENT}%). Finish the current step only, commit, and tell the user."
fi
if [ "$usage_percent" -ge "$WRAP_UP_AT_PERCENT" ]; then
  allow_with_note "Agent kit: plan usage is ${usage_percent}% (wrap-up starts at ${WRAP_UP_AT_PERCENT}%). Finish the current step only, do not start new work. Run the tests, commit, write the plan for the next stage to .agent/plans/, then run 'bash ~/.claude/agent-kit/pause.sh \"usage wrap-up\"', set a one-time wake-up for the reset time that sends exactly '$AUTO_RESUME_MESSAGE', and tell the user with the list of open questions."
fi

exit 0

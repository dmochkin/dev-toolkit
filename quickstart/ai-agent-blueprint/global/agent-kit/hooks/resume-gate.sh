#!/bin/bash
# UserPromptSubmit hook, in projects that use the agent kit.
#
# Decides whether a paused project may start working again:
#   - the user answers "go" / "continue"  -> pause lifted. Not "yes": that is the answer to
#     too many other questions (UD-13).
#   - an in-session wake-up sends AUTO_RESUME_MESSAGE:
#       at night, after the reset time  -> pause lifted
#       during the day                  -> stays paused, user is asked "Cap reset, continue work?"
#       before the reset time           -> stays paused, agent sets a new wake-up
#   - any other message                 -> stays paused, agent is reminded
# The usage gate still checks usage after a resume, so a resume cannot go past 80%.

source "$HOME/.claude/agent-kit/lib/common.sh"

project_uses_agent_kit || exit 0
project_is_paused || exit 0

hook_input=$(cat)
prompt=$(jq -r '.prompt // ""' <<<"$hook_input")
# Lowercase, and drop spaces and punctuation at the ends, so "Go!" and " continue." match.
short_answer=$(tr '[:upper:]' '[:lower:]' <<<"$prompt" | sed -E 's/^[[:space:][:punct:]]+//; s/[[:space:][:punct:]]+$//')
reason=$(paused_reason)
resume_after=$(jq -r '.resume_after // empty' "$(paused_state_file)" 2>/dev/null)
open_questions=$(count_open_questions)

lift_pause() {
  rm -f "$(paused_state_file)"
}

case "$short_answer" in
  go|"go ahead"|continue|"continue work")
    lift_pause
    add_context "UserPromptSubmit" "Agent kit: the user lifted the pause (it was: $reason). First call $USAGE_TOOL_NAME to get a fresh reading; the ${WRAP_UP_AT_PERCENT}%/${HARD_STOP_AT_PERCENT}% limits still apply. Then continue from the latest plan in .agent/plans/."
    ;;
esac

if [ "$prompt" = "$AUTO_RESUME_MESSAGE" ]; then
  now=$(date +%s)
  if [ -n "$resume_after" ] && [ "$now" -lt "$resume_after" ]; then
    add_context "UserPromptSubmit" "Agent kit: this wake-up came before the usage reset ($(format_time "$resume_after")). Work stays paused. Set a new one-time wake-up for that time that sends exactly '$AUTO_RESUME_MESSAGE', then stop."
  fi
  if is_night_resume_window; then
    lift_pause
    add_context "UserPromptSubmit" "Agent kit: night auto-resume. The pause is lifted (it was: $reason). First call $USAGE_TOOL_NAME to get a fresh reading; if usage is still at or over ${WRAP_UP_AT_PERCENT}%, pause again. Then continue from the latest plan in .agent/plans/."
  fi
  send_notification "Cap reset, continue work?" "$(basename "$CLAUDE_PROJECT_DIR"): usage limit reset. Open questions: $open_questions." "Agent kit: cap reset, continue work? Open questions: $open_questions."
  add_context "UserPromptSubmit" "Agent kit: the usage limit has reset, but it is daytime, so work does not resume on its own. Use no tools except reading .agent/questions.md. Show the user exactly 'Cap reset, continue work? Reply go to continue.' followed by the open questions from .agent/questions.md, then stop and wait."
fi

add_context "UserPromptSubmit" "Agent kit: work on this project is paused ($reason). It resumes only when the user answers 'go' or 'continue'. Answer the user's message; tools other than reading and writing .agent/ files are refused while paused."

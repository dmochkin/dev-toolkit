#!/bin/bash
# SessionStart hook: refuses to start a session that could bill outside the subscription.
#
# If ANTHROPIC_API_KEY or ANTHROPIC_AUTH_TOKEN is set, Claude Code uses it instead of
# your subscription login and usage is billed per token. Same for an apiKeyHelper setting.

source "$HOME/.claude/agent-kit/lib/common.sh"

stop_session() {
  local reason="$1"
  jq -n --arg reason "$reason" '{ continue: false, stopReason: $reason }'
  exit 0
}

if [ -n "$ANTHROPIC_API_KEY" ] || [ -n "$ANTHROPIC_AUTH_TOKEN" ]; then
  stop_session "Blocked by agent kit: an Anthropic API key is set in the environment. Usage would be billed outside the subscription. Remove ANTHROPIC_API_KEY / ANTHROPIC_AUTH_TOKEN and restart."
fi

settings_files=("$HOME/.claude/settings.json")
if [ -n "$CLAUDE_PROJECT_DIR" ]; then
  settings_files+=("$CLAUDE_PROJECT_DIR/.claude/settings.json" "$CLAUDE_PROJECT_DIR/.claude/settings.local.json")
fi

for settings_file in "${settings_files[@]}"; do
  [ -f "$settings_file" ] || continue
  if jq -e '.apiKeyHelper // empty' "$settings_file" >/dev/null 2>&1; then
    stop_session "Blocked by agent kit: apiKeyHelper is set in $settings_file. Usage would be billed outside the subscription. Remove it and restart."
  fi
  # A key can also be set through the "env" block of a settings file.
  if jq -e '.env // {} | (.ANTHROPIC_API_KEY // .ANTHROPIC_AUTH_TOKEN // empty)' "$settings_file" >/dev/null 2>&1; then
    stop_session "Blocked by agent kit: an Anthropic API key is set in the env block of $settings_file. Usage would be billed outside the subscription. Remove it and restart."
  fi
done

if project_uses_agent_kit || session_is_dev_toolkit; then
  usage=$(current_usage_percent)
  if [ "$usage" = "unknown" ]; then
    usage_text="unknown, so call $USAGE_TOOL_NAME (load it with ToolSearch) before anything else"
  else
    usage_text="${usage}%"
  fi
  note="Agent kit is active for this project. Plan usage right now: $usage_text. Wrap-up starts at ${WRAP_UP_AT_PERCENT}%, hard stop at ${HARD_STOP_AT_PERCENT}%."
  if project_is_paused; then
    note="$note Work is paused ($(paused_reason)); it resumes only when the user answers 'go' or 'continue'."
  fi
  jq -n --arg note "$note" '{ hookSpecificOutput: { hookEventName: "SessionStart", additionalContext: $note } }'
fi
exit 0

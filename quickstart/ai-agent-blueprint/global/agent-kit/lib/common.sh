#!/bin/bash
# Shared helpers for the agent kit hooks.

KIT_DIR="$HOME/.claude/agent-kit"
source "$KIT_DIR/config.sh"
source "$KIT_DIR/lib/notify.sh"

# A project opts in to the agent rules by having an .agent folder.
project_uses_agent_kit() {
  [ -n "$CLAUDE_PROJECT_DIR" ] && [ -d "$CLAUDE_PROJECT_DIR/.agent" ]
}

# A session in dev-toolkit (or one of its worktrees), where the manager runs.
# It has no .agent folder, but the usage gate applies to it too.
session_is_dev_toolkit() {
  [ -n "$CLAUDE_PROJECT_DIR" ] && [ -d "$DEV_TOOLKIT_DIR" ] || return 1
  local session_dir toolkit_dir
  session_dir=$(cd -P "$CLAUDE_PROJECT_DIR" 2>/dev/null && pwd) || return 1
  toolkit_dir=$(cd -P "$DEV_TOOLKIT_DIR" && pwd)
  case "$session_dir/" in "$toolkit_dir/"*) return 0 ;; esac
  return 1
}

# Prints the real absolute path: links followed, "." and ".." gone, relative paths taken
# from the project. The file need not exist yet (a Write creates it), so the deepest
# folder that exists is resolved and the missing parts are added back.
# Paths are compared after this, so ~/.claude/../.claude/agent-kit is still the kit.
resolve_path() {
  local path="$1" missing="" part resolved
  case "$path" in
    /*) ;;
    *) path="${CLAUDE_PROJECT_DIR:-$(pwd)}/$path" ;;
  esac
  if [ -e "$path" ] && resolved=$(realpath "$path" 2>/dev/null); then
    echo "$resolved"
    return
  fi
  while [ -n "$path" ] && [ ! -d "$path" ]; do
    missing="${path##*/}${missing:+/$missing}"
    path="${path%/*}"
  done
  resolved=$(cd -P "${path:-/}" 2>/dev/null && pwd) || resolved=""
  [ "$resolved" != / ] || resolved=""
  while IFS= read -r -d / part; do
    case "$part" in
      ''|.) ;;
      ..) resolved="${resolved%/*}" ;;
      *) resolved="$resolved/$part" ;;
    esac
  done <<<"${missing:+$missing/}"
  echo "${resolved:-/}"
}

paused_state_file() {
  echo "$CLAUDE_PROJECT_DIR/.agent/state/paused.json"
}

project_is_paused() {
  [ -f "$(paused_state_file)" ]
}

# Open questions are lines starting with "- [ ]" in .agent/questions.md.
count_open_questions() {
  local count
  count=$(grep -c '^- \[ \]' "$CLAUDE_PROJECT_DIR/.agent/questions.md" 2>/dev/null)
  echo "${count:-0}"
}

paused_reason() {
  jq -r '.reason // "unknown reason"' "$(paused_state_file)" 2>/dev/null || echo "unknown reason"
}

# Prints how many seconds ago the usage reading was saved.
# Fails (prints nothing) when there is no usable reading.
usage_reading_age_seconds() {
  local saved_at
  saved_at=$(jq -r '.saved_at // empty | floor' "$USAGE_STATE_FILE" 2>/dev/null)
  case "$saved_at" in
    ''|*[!0-9]*) return 1 ;;
  esac
  echo $(( $(date +%s) - saved_at ))
}

# Prints the higher of the 5-hour and weekly usage percentages, rounded down.
# Prints "unknown" when either window is missing or the reading is older than
# the given number of seconds (default: USAGE_READING_MAX_AGE_SECONDS).
current_usage_percent() {
  local max_age_seconds="${1:-$USAGE_READING_MAX_AGE_SECONDS}"
  local age_seconds

  if ! age_seconds=$(usage_reading_age_seconds); then
    echo "unknown"
    return
  fi
  if [ "$age_seconds" -gt "$max_age_seconds" ]; then
    echo "unknown"
    return
  fi

  jq -r '
    [ .five_hour_percent, .seven_day_percent ]
    | map(select(type == "number"))
    | if length < 2 then "unknown" else (max | floor | tostring) end
  ' "$USAGE_STATE_FILE" 2>/dev/null || echo "unknown"
}

# Succeeds only when the latest reading says extra usage is switched off.
# A missing answer counts as "maybe on", so work stops rather than risk a charge.
extra_usage_is_off() {
  jq -e '.extra_usage_enabled == false' "$USAGE_STATE_FILE" >/dev/null 2>&1
}

# Prints the reset time (seconds since 1970) of the window that is over the hard stop,
# or of the later one when both are. Prints nothing when it is not known.
reset_time_of_full_window() {
  jq -r --argjson limit "$HARD_STOP_AT_PERCENT" '
    [ (select((.five_hour_percent // 0) >= $limit) | .five_hour_resets_at),
      (select((.seven_day_percent // 0) >= $limit) | .seven_day_resets_at) ]
    | map(select(type == "number"))
    | if length == 0 then empty else max end
  ' "$USAGE_STATE_FILE" 2>/dev/null
}

is_night_resume_window() {
  local hour
  hour=$((10#$(date +%H)))
  [ "$hour" -ge "$NIGHT_RESUME_START_HOUR" ] || [ "$hour" -lt "$NIGHT_RESUME_END_HOUR" ]
}

format_time() {
  local seconds_since_1970="$1"
  # date -r on macOS, date -d on Linux.
  date -r "$seconds_since_1970" "+%a %H:%M" 2>/dev/null \
    || date -d "@$seconds_since_1970" "+%a %H:%M" 2>/dev/null \
    || echo "unknown time"
}

# Writes the pause file. A paused project refuses all work until it is resumed.
# Usage: pause_project "reason" [resume-after time in seconds since 1970]
pause_project() {
  local reason="$1"
  local resume_after="${2:-}"
  mkdir -p "$(dirname "$(paused_state_file)")"
  jq -n --arg reason "$reason" --arg resume_after "$resume_after" --argjson now "$(date +%s)" '{
    reason: $reason,
    paused_at: $now,
    resume_after: (if $resume_after == "" then null else ($resume_after | tonumber) end)
  }' > "$(paused_state_file)"
}

# Refuses the current tool call and tells Claude why.
deny_tool_call() {
  local reason="$1"
  jq -n --arg reason "$reason" '{
    hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: "deny",
      permissionDecisionReason: $reason
    }
  }'
  exit 0
}

# Shows the user a permission prompt for the current tool call.
ask_user_first() {
  local reason="$1"
  jq -n --arg reason "$reason" '{
    hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: "ask",
      permissionDecisionReason: $reason
    }
  }'
  exit 0
}

# Lets the tool call go through, with a note added to Claude's context.
allow_with_note() {
  local note="$1"
  jq -n --arg note "$note" '{
    hookSpecificOutput: {
      hookEventName: "PreToolUse",
      additionalContext: $note
    }
  }'
  exit 0
}

# Adds a note to Claude's context from any hook event that supports it.
add_context() {
  local event_name="$1"
  local note="$2"
  jq -n --arg event "$event_name" --arg note "$note" '{
    hookSpecificOutput: { hookEventName: $event, additionalContext: $note }
  }'
  exit 0
}

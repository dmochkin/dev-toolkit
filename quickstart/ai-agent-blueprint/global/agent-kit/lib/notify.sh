#!/bin/bash
# Sends a notification to this computer (macOS, or Linux with notify-send) and, if set up,
# to the phone through ntfy.sh.
# Both are free and use no AI tokens.

# Usage: send_notification "title" "message for the Mac" ["message for the phone"]
# The phone message leaves this computer, so callers pass one without project names or details.
send_notification() {
  local title="$1"
  local mac_message="$2"
  local phone_message="${3:-$2}"

  # Tests set this to collect notifications in a file instead of showing them.
  if [ -n "$AGENT_KIT_NOTIFY_LOG" ]; then
    echo "$title | $mac_message | $phone_message" >> "$AGENT_KIT_NOTIFY_LOG"
    return 0
  fi

  # Text goes in as arguments, so quotes in the message cannot break the script.
  # macOS shows it with osascript; Linux with notify-send when the desktop has it.
  if [ "$(uname -s)" = Darwin ]; then
    osascript \
      -e 'on run argv' \
      -e 'display notification (item 2 of argv) with title (item 1 of argv)' \
      -e 'end run' \
      "$title" "$mac_message" >/dev/null 2>&1 &
  elif command -v notify-send >/dev/null 2>&1; then
    notify-send -- "$title" "$mac_message" >/dev/null 2>&1 &
  fi

  if [ -s "$NTFY_TOPIC_FILE" ]; then
    local topic
    topic=$(head -n 1 "$NTFY_TOPIC_FILE" | tr -d '[:space:]')
    curl --silent --max-time 10 \
      --header "Title: $title" \
      --data "$phone_message" \
      "https://ntfy.sh/$topic" >/dev/null 2>&1 &
  fi
}

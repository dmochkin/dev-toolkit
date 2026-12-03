#!/bin/bash
# Sends the manager's notification through the agent kit's notifier.
#
#   bash .claude/skills/manager/scripts/notify.sh "<mac message>" "<phone message>"
#
# The phone message leaves the computer, so it holds only numbers, never project names.

set -uo pipefail

mac_message="${1:?Usage: notify.sh \"<mac message>\" \"<phone message>\"}"
phone_message="${2:?Usage: notify.sh \"<mac message>\" \"<phone message>\"}"

if ! source "$HOME/.claude/agent-kit/lib/common.sh" 2>/dev/null; then
  echo "notify: the agent kit is not installed (~/.claude/agent-kit), so no notification was sent." >&2
  exit 1
fi
send_notification "dev-toolkit manager" "$mac_message" "$phone_message"
echo "notified"

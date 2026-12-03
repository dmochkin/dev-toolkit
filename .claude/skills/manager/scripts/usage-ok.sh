#!/bin/bash
# Says whether a manager run may start: both the 5-hour and the weekly window must be at or
# below the start limit, the reading must be fresh, and extra usage must be off.
#
#   bash .claude/skills/manager/scripts/usage-ok.sh
#
# Call mcp__ccd_session_mgmt__get_usage first: the agent kit saves its answer.
# Prints "ok: ..." and exits 0, or "stop: <reason>" and exits 1.

set -uo pipefail
source "$(dirname "$0")/lib.sh"

if ! source "$HOME/.claude/agent-kit/lib/common.sh" 2>/dev/null; then
  echo "stop: the agent kit is not installed (~/.claude/agent-kit), so usage cannot be checked."
  exit 1
fi

usage_percent=$(current_usage_percent)
if [ "$usage_percent" = "unknown" ]; then
  echo "stop: no fresh usage reading. Call $USAGE_TOOL_NAME, then run this again."
  exit 1
fi
if ! extra_usage_is_off; then
  echo "stop: extra usage is switched on or unknown, so a run could be billed."
  exit 1
fi

windows=$(jq -r '"5-hour \(.five_hour_percent)%, weekly \(.seven_day_percent)%"' "$USAGE_STATE_FILE")
if [ "$usage_percent" -gt "$MANAGER_START_LIMIT_PERCENT" ]; then
  echo "stop: usage is above ${MANAGER_START_LIMIT_PERCENT}% ($windows), so a run might not finish."
  exit 1
fi
echo "ok: $windows"

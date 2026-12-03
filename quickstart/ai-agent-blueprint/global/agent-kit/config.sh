#!/bin/bash
# Agent kit settings. Change numbers here, not inside the hook scripts.

# Usage thresholds, in percent of the plan's 5-hour and weekly limits.
# The higher of the two windows counts. The rest (20%) is kept for the user's own use.
WRAP_UP_AT_PERCENT=78    # agents finish the current step, save a plan, then pause
HARD_STOP_AT_PERCENT=80  # every tool call is refused

# Above this usage, file edits and shell commands need a very recent reading.
STRICT_CHECK_ABOVE_PERCENT=70
STRICT_USAGE_READING_MAX_AGE_SECONDS=120

# Below the strict level, a reading older than this is treated as unknown. Five minutes:
# usage can climb fast, and an older reading could hide a jump past the hard stop.
USAGE_READING_MAX_AGE_SECONDS=300

# Hours (24h, local time) when work may resume on its own after a cap reset.
# 23 to 5 means 11:00 PM up to 4:59 AM.
NIGHT_RESUME_START_HOUR=23
NIGHT_RESUME_END_HOUR=5

# The exact message an in-session wake-up sends to ask for an automatic resume.
AUTO_RESUME_MESSAGE="AGENT-KIT-AUTO-RESUME"

# The tool that reads plan usage. Only agents can call it; a hook saves its answer.
USAGE_TOOL_NAME="mcp__ccd_session_mgmt__get_usage"

# Where the latest usage reading is saved (usage is per account, so one file for all projects).
USAGE_STATE_FILE="$HOME/.claude/agent-kit/state/usage.json"

# dev-toolkit, where the manager runs. Its sessions are usage-gated like kit projects,
# and its management/STOP.md stops all agent work.
DEV_TOOLKIT_DIR="$HOME/Developer/dev-toolkit"

# Optional phone notifications through ntfy.sh (free).
# Put a private topic name in this file to turn them on; leave the file absent to keep them off.
NTFY_TOPIC_FILE="$HOME/.claude/agent-kit/state/ntfy-topic"

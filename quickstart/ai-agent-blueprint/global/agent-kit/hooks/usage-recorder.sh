#!/bin/bash
# PostToolUse hook for the app's usage tool (mcp__ccd_session_mgmt__get_usage).
#
# The Claude desktop app does not run custom status lines, and hooks cannot call
# the usage tool themselves. So agents call the tool, and this hook saves its answer
# to the usage file that the usage gate reads.

source "$HOME/.claude/agent-kit/lib/common.sh"

hook_input=$(cat)

# The tool's answer can arrive as an object, as JSON text, or as a list of text blocks.
# Look through all of it for the "plan" part that holds the usage windows.
plan=$(jq -c '
  [ .tool_response | .. | (if type == "string" then (fromjson? // empty) else . end) ]
  | map(.. | objects | select((.plan? | type) == "object" and (.plan.windows? | type) == "array") | .plan)
  | first // empty
' <<<"$hook_input" 2>/dev/null)

if [ -z "$plan" ]; then
  add_context "PostToolUse" "Agent kit: could not read usage from this answer. The usage gate will treat usage as unknown."
fi

if [ "$(jq -r '.status' <<<"$plan")" != "ok" ]; then
  add_context "PostToolUse" "Agent kit: the usage tool did not return plan limits (status: $(jq -r '.status' <<<"$plan")). The usage gate will treat usage as unknown."
fi

mkdir -p "$(dirname "$USAGE_STATE_FILE")"
temporary_file="$USAGE_STATE_FILE.tmp"
jq --argjson now "$(date +%s)" '
  def to_seconds_since_1970:
    if type == "string" then (sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) else null end;
  def window(label_test):
    (.windows | map(select(.label | label_test)) | first) // {};

  window(test("5-hour"; "i")) as $five_hour
  | window(test("weekly"; "i") and test("all models"; "i")) as $seven_day
  | {
      five_hour_percent:   ($five_hour.percentUsed // null),
      seven_day_percent:   ($seven_day.percentUsed // null),
      five_hour_resets_at: ($five_hour.resetsAt | to_seconds_since_1970),
      seven_day_resets_at: ($seven_day.resetsAt | to_seconds_since_1970),
      # Not "// null": that would turn false (off) into null (unknown).
      extra_usage_enabled: (.extraUsage.enabled | if type == "boolean" then . else null end),
      saved_at: $now
    }
' <<<"$plan" > "$temporary_file" && mv "$temporary_file" "$USAGE_STATE_FILE"

summary=$(jq -r '"5-hour \(.five_hour_percent // "?")%, weekly \(.seven_day_percent // "?")%, extra usage \(if .extra_usage_enabled == false then "off" else "ON or unknown" end)"' "$USAGE_STATE_FILE")
add_context "PostToolUse" "Agent kit saved the usage reading: $summary."

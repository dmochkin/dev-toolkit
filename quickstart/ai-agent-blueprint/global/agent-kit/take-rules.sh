#!/bin/bash
# Takes in the rules the dev-toolkit manager staged for this project.
# Usage: bash ~/.claude/agent-kit/take-rules.sh
#
# The manager writes new rules to .agent/rules-incoming/, so rules never change under a task
# that is running. Agents run this at the start of each task (agent-loop) and of design work.
# It moves the staged files into .agent/rules/, a plain overwrite. Agents cannot write either
# folder themselves.

source "$HOME/.claude/agent-kit/lib/common.sh"

if ! project_uses_agent_kit; then
  echo "Not an agent kit project (no .agent folder in ${CLAUDE_PROJECT_DIR:-unknown folder}). Nothing taken."
  exit 1
fi

incoming_dir="$CLAUDE_PROJECT_DIR/.agent/rules-incoming"
rules_dir="$CLAUDE_PROJECT_DIR/.agent/rules"
taken=0
for rules_file in coding-style.md user-decisions.md; do
  [ -f "$incoming_dir/$rules_file" ] || continue
  mkdir -p "$rules_dir"
  mv "$incoming_dir/$rules_file" "$rules_dir/$rules_file"
  echo "Took the new $rules_file into .agent/rules/."
  taken=$((taken + 1))
done
[ "$taken" -gt 0 ] || echo "No new rules waiting."
exit 0

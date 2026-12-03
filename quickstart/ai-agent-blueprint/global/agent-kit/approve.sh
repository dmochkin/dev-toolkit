#!/bin/bash
# The user approves a project's task list and done checklist, so the build loop may start.
# Usage, from your own terminal (agents are refused this script and the file it writes):
#
#   bash ~/.claude/agent-kit/approve.sh [project folder]     (default: the current folder)
#
# Writes .agent/approved.md with today's date. The approval lives in a file only the user
# writes, so an agent cannot approve its own plan by editing .agent/tasks.md.

set -euo pipefail

project_folder="$(cd "${1:-.}" && pwd)"
tasks_file="$project_folder/.agent/tasks.md"
checklist_file="$project_folder/.agent/done-checklist.md"
approval_file="$project_folder/.agent/approved.md"

for needed in "$tasks_file" "$checklist_file"; do
  if [ ! -f "$needed" ]; then
    echo "Not approved: $needed does not exist. Build the task list and done checklist first (designer skill)." >&2
    exit 1
  fi
done

task_count=$(grep -cE '^## T-[0-9]+' "$tasks_file" || true)
item_count=$(grep -cE '^- \[[ xX]\]' "$checklist_file" || true)
if [ "$task_count" -eq 0 ]; then
  echo "Not approved: $tasks_file lists no tasks (## T-01 ...)." >&2
  exit 1
fi

today=$(date +%Y-%m-%d)
cat > "$approval_file" <<EOF
# Approvals

Only the user writes this file, with ~/.claude/agent-kit/approve.sh; the kit refuses agents.
The build loop starts only when both lines are here.

Task list: approved $today ($task_count tasks)
Done checklist: approved $today ($item_count items)
EOF
echo "Approved in $approval_file: the task list ($task_count tasks) and the done checklist ($item_count items)."
echo "Start the build with the agent-loop skill when you want."

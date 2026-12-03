#!/bin/bash
# Copies the rules from dev-toolkit's main branch into projects. A plain overwrite: the master
# always wins. Only what the user merged is distributed, never the working tree or an open
# manager branch.
#
# The rules are staged in .agent/rules-incoming/, never written into .agent/rules/ directly:
# the project's agents take them in with the kit's take-rules.sh at the start of their next
# task, so rules never change under a task that is running. So no project is skipped for
# building or being paused, and a project that works at night still gets its rules.
#
#   bash .claude/skills/manager/scripts/distribute.sh <project name>...
#
# Each project is a folder in ~/Developer with an .agent folder. Prints one line per project:
# "distributed: <project>" or "skipped: <project>: <reason>". Exits 1 if any was skipped.

set -uo pipefail
source "$(dirname "$0")/lib.sh"

[ "$#" -gt 0 ] || { echo "Usage: distribute.sh <project name>..." >&2; exit 2; }

any_skipped=false
for project in "$@"; do
  case "$project" in
    ""|*/*|.|..) echo "skipped: $project: not a project folder name"; any_skipped=true; continue ;;
  esac
  project_dir="$developer_dir/$project"
  if [ ! -d "$project_dir/.agent" ]; then
    echo "skipped: $project: no .agent folder"
    any_skipped=true
    continue
  fi
  target_dir="$project_dir/.agent/rules-incoming"
  mkdir -p "$target_dir"
  copied_all=true
  for rules_file in "${distributed_rules[@]}"; do
    temporary_file="$target_dir/.$rules_file.tmp"
    if git -C "$toolkit_dir" show "main:rules/$rules_file" > "$temporary_file" 2>/dev/null; then
      mv "$temporary_file" "$target_dir/$rules_file"
    else
      rm -f "$temporary_file"
      copied_all=false
    fi
  done
  if [ "$copied_all" = true ]; then
    echo "distributed: $project"
  else
    echo "skipped: $project: could not read the rules from main"
    any_skipped=true
  fi
done

[ "$any_skipped" = false ]

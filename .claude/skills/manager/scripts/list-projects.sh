#!/bin/bash
# Lists the managed projects and where each one stands, for the project list (daily run).
#
#   bash .claude/skills/manager/scripts/list-projects.sh
#
# A managed project is a folder in ~/Developer (other than dev-toolkit) with
# .agent/to-manager/status.md. A project listed in management/projects.md whose folder or
# status file is gone is "missing". Prints one tab-separated line per project:
#   <name>  <status>  <current task>  <listed | new>
# "new" means it is not in management/projects.md yet.

set -uo pipefail
source "$(dirname "$0")/lib.sh"

projects_file="$toolkit_dir/management/projects.md"
listed=""
[ -f "$projects_file" ] && listed=$(sed -n 's/^## //p' "$projects_file")
is_listed() { grep -qxF -- "$1" <<<"$listed"; }

# Prints the value after "<field>:" in a status file, without the "(since ...)" part.
status_field() {
  sed -n "s/^$1:[[:space:]]*//p" "$2" | head -n 1 | sed -E 's/[[:space:]]*\(since [^)]*\)[[:space:]]*$//'
}

found=""
for folder in "$developer_dir"/*/; do
  name=$(basename "$folder")
  [ "$folder" -ef "$toolkit_dir" ] && continue
  status_file="$folder/.agent/to-manager/status.md"
  [ -f "$status_file" ] || continue
  found="$found$name"$'\n'
  if is_listed "$name"; then where=listed; else where=new; fi
  printf '%s\t%s\t%s\t%s\n' "$name" "$(status_field Status "$status_file")" "$(status_field "Current task" "$status_file")" "$where"
done

while IFS= read -r name; do
  [ -n "$name" ] || continue
  grep -qxF -- "$name" <<<"$found" && continue
  printf '%s\tmissing\t-\tlisted\n' "$name"
done <<<"$listed"

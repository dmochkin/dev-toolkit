#!/bin/bash
# PreToolUse hook that runs only inside the reviewer agents (set in their frontmatter).
#
# The reviewer must judge the code from the code alone, so it may not read:
#   docs/ (PRD, design, runbook), .agent/ (plans, questions, tasks) except .agent/rules/,
#   .claude/, README, CLAUDE.md,
#   git history or commit messages.
# Read, Grep and Glob are checked by their resolved path (".." and symlinks followed), which
# must stay inside the project; a Glob pattern or Grep glob may not climb out with "..".
# Bash is an allow-list: only the review diff script and the checks script, because any
# other command can read anything.

hook_input=$(cat)
tool_name=$(jq -r '.tool_name // ""' <<<"$hook_input")

refuse() {
  jq -n --arg reason "Reviewer guard: $1 Review the code from the code alone." '{
    hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: "deny",
      permissionDecisionReason: $reason
    }
  }'
  exit 0
}

# Prints an absolute path with ".", ".." and symlinks resolved, even when the file, or
# some of the folders above it, do not exist yet. Relative paths count from the second
# argument. (The same as the kit's resolve_path; this hook runs on its own.)
resolve_path() {
  local path="$1" base="$2"
  case "$path" in
    /*) ;;
    "~") path="$HOME" ;;
    "~/"*) path="$HOME/${path#"~/"}" ;;
    *) path="$base/$path" ;;
  esac
  local existing="$path" rest=""
  while [ ! -d "$existing" ]; do
    rest="/$(basename "$existing")$rest"
    existing=$(dirname "$existing")
  done
  local result part link_target hops=0
  result=$(cd -P "$existing" && pwd) || return 1
  local -a parts
  IFS='/' read -ra parts <<<"${rest#/}"
  for part in "${parts[@]}"; do
    case "$part" in
      ''|.) ;;
      ..) result=$(dirname "$result") ;;
      *) result="${result%/}/$part" ;;
    esac
  done
  while [ -L "$result" ] && [ "$hops" -lt 20 ]; do
    link_target=$(readlink "$result")
    case "$link_target" in /*) ;; *) link_target="$(dirname "$result")/$link_target" ;; esac
    result=$(resolve_path "$link_target" /)
    hops=$((hops + 1))
  done
  echo "$result"
}

project_dir=$(resolve_path "${CLAUDE_PROJECT_DIR:-$(pwd)}" /)

# The path relative to the project after resolving it, "." for the project itself, or
# "outside:<path>" when it resolves to somewhere else.
relative_path() {
  local real
  real=$(resolve_path "${1:-.}" "$project_dir")
  case "$real" in
    "$project_dir") echo . ;;
    "$project_dir"/*) echo "${real#"$project_dir"/}" ;;
    *) echo "outside:$real" ;;
  esac
}

is_forbidden_path() {
  case "$(relative_path "$1")" in
    outside:*)
      return 0 ;;
    .agent/rules|.agent/rules/*)
      return 1 ;;
    docs|docs/*|.agent|.agent/*|.claude|.claude/*|.git|.git/*|README*|CLAUDE.md|*/CLAUDE.md|*/README*)
      return 0 ;;
  esac
  return 1
}

case "$tool_name" in
  Read)
    file_path=$(jq -r '.tool_input.file_path // ""' <<<"$hook_input")
    is_forbidden_path "$file_path" && refuse "$(relative_path "$file_path") is off limits for the reviewer."
    ;;

  Grep|Glob)
    search_path=$(jq -r '.tool_input.path // ""' <<<"$hook_input")
    # Searching the whole project would also search the docs, so a folder is required.
    case "$(relative_path "${search_path:-.}")" in
      .)
        refuse "search inside an application folder (for example src/ or tests/), not the whole project." ;;
    esac
    is_forbidden_path "${search_path:-.}" && refuse "$(relative_path "$search_path") is off limits for the reviewer."
    # Glob's pattern and Grep's file filter are joined to the folder, so they may not climb out.
    if [ "$tool_name" = Glob ]; then
      path_pattern=$(jq -r '.tool_input.pattern // ""' <<<"$hook_input")
    else
      path_pattern=$(jq -r '.tool_input.glob // ""' <<<"$hook_input")
    fi
    case "$path_pattern" in
      /*|"~"*|*..*)
        refuse "a search pattern may not leave the folder (no .., no absolute path): $path_pattern" ;;
    esac
    ;;

  Bash)
    command_text=$(jq -r '.tool_input.command // ""' <<<"$hook_input")
    # Exactly one of these, with nothing chained: the review diff (optionally against a
    # branch or commit), or the checks. grep reads line by line, so a second line is refused.
    case "$command_text" in *$'\n'*|*$'\r'*) refuse "one command per call, on one line." ;; esac
    if ! grep -Eq '^[[:space:]]*bash[[:space:]]+(\./)?scripts/(review-diff\.sh([[:space:]]+[A-Za-z0-9][A-Za-z0-9._/~^-]*)?|check\.sh)[[:space:]]*$' <<<"$command_text"; then
      refuse "the only commands allowed are 'bash scripts/review-diff.sh' (optionally with a base branch) and 'bash scripts/check.sh'. Read code with Read, Grep and Glob."
    fi
    ;;
esac

exit 0

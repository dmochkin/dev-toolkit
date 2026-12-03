#!/bin/bash
# PreToolUse hook that runs only inside the reviewer agents (set in their frontmatter).
#
# The reviewer must judge the code from the code alone, so it may not read:
#   docs/ (PRD, design, runbook), .agent/ (plans, questions, tasks) except .agent/rules/,
#   .claude/, README, CLAUDE.md,
#   git history or commit messages.
# Read, Grep and Glob are checked by path. Bash is an allow-list: only the review diff
# script and the checks script, because any other command can read anything.

hook_input=$(cat)
tool_name=$(jq -r '.tool_name // ""' <<<"$hook_input")
project_dir="${CLAUDE_PROJECT_DIR:-$(pwd)}"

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

# Paths are compared relative to the project, so "./docs/x" and "/full/path/docs/x" both match.
relative_path() {
  local path="${1#"$project_dir"/}"
  path="${path#./}"
  echo "$path"
}

is_forbidden_path() {
  case "$(relative_path "$1")" in
    # ".." could climb out of an allowed folder, for example src/../docs/design.md.
    ..|../*|*/..|*/../*)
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
      ""|.|"$project_dir")
        refuse "search inside an application folder (for example src/ or tests/), not the whole project." ;;
    esac
    is_forbidden_path "$search_path" && refuse "$(relative_path "$search_path") is off limits for the reviewer."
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

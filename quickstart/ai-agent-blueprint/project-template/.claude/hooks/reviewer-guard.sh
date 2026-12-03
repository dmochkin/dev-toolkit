#!/bin/bash
# PreToolUse hook that runs only inside the reviewer agents (set in their frontmatter).
#
# The reviewer must judge the code from the code alone, so it may not read:
#   docs/ (PRD, design, runbook), .agent/ (plans, questions, tasks) except .agent/rules/,
#   .claude/, README, CLAUDE.md,
#   git history or commit messages.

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
    # Git options may come before the subcommand, like "git -C app log".
    if grep -Eq '(^|[^[:alnum:]_])git([[:space:]]+(-C|-c)[[:space:]]+[^[:space:]]+|[[:space:]]+-[^[:space:]]+)*[[:space:]]+(log|show|reflog|blame|annotate|cat-file|notes|format-patch|whatchanged|shortlog|rev-list)([^[:alnum:]_-]|$)' <<<"$command_text"; then
      refuse "git history and commit messages are off limits. Use bash scripts/review-diff.sh."
    fi
    if grep -Eq '(^|[^[:alnum:]_])gh[[:space:]]' <<<"$command_text"; then
      refuse "gh is off limits."
    fi
    if grep -Eq '(^|[[:space:]/"'"'"'=])(docs|\.agent|\.claude|\.git)(/|[[:space:]"'"'"']|$)|README|CLAUDE\.md|COMMIT_EDITMSG' <<<"$command_text"; then
      refuse "this command touches files that are off limits (docs, .agent, .claude, .git, README, CLAUDE.md)."
    fi
    ;;
esac

exit 0

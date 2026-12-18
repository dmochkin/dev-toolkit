#!/bin/bash
# PreToolUse hook that runs only while the manager works: the manager-daily and
# manager-weekly skills and the manager-opus agent set it in their frontmatter. The kit's
# global guards still run too.
#
# The manager is the one agent that reaches outside its own folder, so its reach is
# enforced here, not only written in its skill:
#   - files: writes only to dev-toolkit's rules/, management/ and quickstart/stack-templates/,
#     and to each project's .agent/rules-incoming/ (never .agent/rules/ directly);
#     in management/recommendations/, only to this run's files (named with today's date);
#   - Bash: an allow-list of reading commands, safe git commands on dev-toolkit only, and the
#     manager's scripts; no option that runs a program or writes a file;
#   - other tools: an allow-list.

hook_input=$(cat)
tool_name=$(jq -r '.tool_name // ""' <<<"$hook_input")

refuse() {
  jq -n --arg reason "Manager guard: $1" '{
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
# argument.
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

toolkit_dir=$(resolve_path "${CLAUDE_PROJECT_DIR:-$(pwd)}" /)
session_cwd=$(jq -r '.cwd // ""' <<<"$hook_input")
[ -n "$session_cwd" ] || session_cwd="$toolkit_dir"
developer_dir=$(dirname "$toolkit_dir")
today=$(date +%Y-%m-%d)
scripts_folder='.claude/manager/scripts'

check_file_write() {
  local target relative project inside
  target=$(resolve_path "$1" "$toolkit_dir")
  case "$target" in
    "$toolkit_dir"/management/recommendations/*)
      relative="${target#"$toolkit_dir"/management/recommendations/}"
      case "$relative" in
        */*) refuse "management/recommendations/ holds only flat files." ;;
        "$today"-*) return 0 ;;
      esac
      refuse "only this run's files ($today-*) may be written in management/recommendations/. Earlier files are the user's record: read them, never change them." ;;
    "$toolkit_dir"/rules/*|"$toolkit_dir"/management/*|"$toolkit_dir"/quickstart/stack-templates/*)
      return 0 ;;
    "$developer_dir"/*)
      relative="${target#"$developer_dir"/}"
      project="${relative%%/*}"
      inside="${relative#*/}"
      if [ "$project" != "$(basename "$toolkit_dir")" ] && [ "$inside" != "$relative" ]; then
        case "$inside" in
          .agent/rules-incoming/*) return 0 ;;
        esac
      fi ;;
  esac
  refuse "the manager writes only rules/, management/ and quickstart/stack-templates/ in dev-toolkit, and .agent/rules-incoming/ in a project (rules reach .agent/rules/ only through take-rules.sh). Refused: $target"
}

# Succeeds when a path, relative to the session's folder, is dev-toolkit or inside it.
inside_toolkit() {
  local target
  target=$(resolve_path "$1" "$session_cwd") || return 1
  case "$target" in "$toolkit_dir"|"$toolkit_dir"/*) return 0 ;; esac
  return 1
}

# Succeeds when a word names an existing local branch of dev-toolkit.
is_branch() {
  case "$1" in ''|-*|*..*) return 1 ;; esac
  git -C "$toolkit_dir" show-ref --verify --quiet "refs/heads/$1"
}

# Succeeds when one git command (its words, without "git") is on the allow-list.
# git works only on dev-toolkit: -C must name it, and the session must be inside it.
git_words_allowed() {
  local -a words options
  words=("$@")
  inside_toolkit . || return 1
  while [ "${words[0]:-}" = "-C" ]; do
    inside_toolkit "${words[1]:-}" || return 1
    words=("${words[@]:2}")
  done
  local subcommand="${words[0]:-}" word
  options=("${words[@]:1}")
  for word in "${options[@]}"; do
    case "$word" in
      # These run a program or write a file wherever they point.
      --upload-pack*|--receive-pack*|--exec*|--output*|--ext-diff|--textconv|-o) return 1 ;;
    esac
  done
  case "$subcommand" in
    status|log|show|diff|rev-parse|merge-base|for-each-ref|ls-files|cat-file|rev-list|add)
      return 0 ;;
    commit)
      for word in "${options[@]}"; do
        case "$word" in
          --no-v*|--am*) return 1 ;;   # --no-verify, --amend, or a short form git accepts
          --*) ;;
          -*n*) return 1 ;;      # -n, or -n among short options such as -nm
        esac
      done
      return 0 ;;
    checkout|switch)
      # A branch name only: no paths (they discard changes), no options.
      [ "${#options[@]}" -eq 1 ] && is_branch "${options[0]}"
      return ;;
    branch)
      # Listing only. A plain word names a new branch unless a listing option makes it a
      # pattern or a commit to compare with.
      local listing=false
      for word in "${options[@]}"; do
        case "$word" in --list|-l|--merged|--no-merged|--contains|--show-current) listing=true ;; esac
      done
      for word in "${options[@]}"; do
        case "$word" in
          --list|-l|--merged|--no-merged|--contains|--show-current|-v|-vv|-a|-r|--format=*|--sort=*) ;;
          -*) return 1 ;;
          *) [ "$listing" = true ] || return 1 ;;
        esac
      done
      return 0 ;;
    pull)
      [ "${options[*]}" = "--ff-only" ] || [ "${options[*]}" = "--quiet --ff-only" ]
      return ;;
    fetch)
      case "${options[*]}" in ""|--quiet|origin|"--quiet origin") return 0 ;; esac
      return 1 ;;
  esac
  return 1
}

# Succeeds when one simple command (no separators) is on the allow-list.
segment_allowed() {
  local -a words
  read -ra words <<<"$1"
  [ "${#words[@]}" -gt 0 ] || return 0
  local word operands=0 skip=false
  case "${words[0]}" in
    git)
      git_words_allowed "${words[@]:1}"
      return ;;
    bash|sh)
      case "${words[1]:-}" in
        "$scripts_folder"/*.sh|"./$scripts_folder"/*.sh|"$toolkit_dir/$scripts_folder"/*.sh)
          case "${words[1]}" in *..*) return 1 ;; esac
          return 0 ;;
      esac
      return 1 ;;
    find)
      for word in "${words[@]}"; do
        case "$word" in -exec|-execdir|-ok|-okdir|-delete|-fprint|-fprint0|-fprintf|-fls) return 1 ;; esac
      done
      return 0 ;;
    cd)
      # Staying in dev-toolkit keeps every git command on dev-toolkit.
      [ "${#words[@]}" -eq 2 ] && inside_toolkit "${words[1]}"
      return ;;
    sort)
      # -o and --output write a file; --compress-program runs one.
      for word in "${words[@]:1}"; do
        case "$word" in
          --output*|--compress-program*) return 1 ;;
          --*) ;;
          -*o*) return 1 ;;
          *@q@*) return 1 ;;   # a quoted word could hide -o
        esac
      done
      return 0 ;;
    uniq)
      # A second file name is where uniq writes.
      for word in "${words[@]:1}"; do
        if [ "$skip" = true ]; then skip=false; continue; fi
        case "$word" in
          -f|-s|-w) skip=true ;;
          -*) ;;
          *) operands=$((operands + 1)) ;;
        esac
      done
      [ "$operands" -le 1 ]
      return ;;
    file)
      for word in "${words[@]:1}"; do
        case "$word" in -*C*|--compile) return 1 ;; esac
      done
      return 0 ;;
    ls|cat|head|tail|grep|wc|date|pwd|cut|diff|comm|basename|dirname|test|"["|true|false|jq|echo|printf|stat)
      return 0 ;;
  esac
  return 1
}

check_bash() {
  local command_text="$1"
  # Command substitution runs inside double quotes too, so it is checked before quotes go.
  if grep -Eq '`|\$\(|<\(|>\(' <<<"$command_text"; then
    refuse "command substitution is not allowed in the manager's commands."
  fi
  # An option in quotes would be blanked below and slip past the checks.
  if grep -Eq "(^|[[:space:]=])['\"]-" <<<"$command_text"; then
    refuse "options may not be quoted in the manager's commands."
  fi
  # Quoted text (messages, patterns) is data: blank it out, then look at the command itself.
  local unquoted
  unquoted=$(sed -E "s/'[^']*'/@q@/g; s/\"([^\"\\\\]|\\\\.)*\"/@q@/g" <<<"$command_text")
  if grep -q "['\"]" <<<"$unquoted"; then
    refuse "could not read the command's quoting."
  fi
  unquoted=$(sed -E 's#[0-9]?>&[0-9]##g; s#[0-9]?>[[:space:]]*/dev/null##g' <<<"$unquoted")
  if grep -q '>' <<<"$unquoted"; then
    refuse "commands may not write files with a redirect. Use the Write or Edit tool, or a manager script."
  fi
  if grep -q '\$' <<<"$unquoted"; then
    refuse "variables are not allowed outside quotes in the manager's commands."
  fi
  local segments="$unquoted" segment newline=$'\n'
  segments="${segments//&&/$newline}"
  segments="${segments//||/$newline}"
  segments="${segments//;/$newline}"
  segments="${segments//|/$newline}"
  segments="${segments//&/$newline}"
  while IFS= read -r segment; do
    segment_allowed "$segment" \
      || refuse "'${segment# }' is not on the manager's list of allowed commands (reading commands, safe git commands, and bash $scripts_folder/<script>.sh)."
  done <<<"$segments"
}

case "$tool_name" in
  Write|Edit|MultiEdit|NotebookEdit)
    check_file_write "$(jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$hook_input")" ;;
  Bash)
    check_bash "$(jq -r '.tool_input.command // ""' <<<"$hook_input")" ;;
  Agent|Task)
    [ "$(jq -r '.tool_input.subagent_type // ""' <<<"$hook_input")" = "manager-opus" ] \
      || refuse "the only agent the manager may start is manager-opus, which runs under this guard." ;;
  Read|Grep|Glob|ToolSearch|WebSearch|WebFetch|mcp__ccd_session_mgmt__get_usage|mcp__ccd_turn__*) ;;
  TaskCreate|TaskUpdate|TaskList|TaskGet|AskUserQuestion) ;;
  *)
    refuse "the manager may not use $tool_name." ;;
esac

exit 0

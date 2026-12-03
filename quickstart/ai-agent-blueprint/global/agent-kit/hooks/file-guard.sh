#!/bin/bash
# PreToolUse hook for Read, Write, Edit, MultiEdit and NotebookEdit, in EVERY project.
#
# Agents never read or write secrets, and never change Claude's settings or the
# agent kit (that would let them switch off their own guards).

source "$HOME/.claude/agent-kit/lib/common.sh"

hook_input=$(cat)
tool_name=$(jq -r '.tool_name // ""' <<<"$hook_input")
file_path=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$hook_input")
[ -n "$file_path" ] || exit 0

file_name=$(basename "$file_path")

# --- Secrets, for every tool, reading included.
case "$file_name" in
  .env.example|.env.sample|.env.template) ;;
  .env|.env.*|*.pem|*.key|*.p12|*.pfx|id_rsa*|id_ed25519*|id_ecdsa*|credentials|credentials.json)
    deny_tool_call "Agent kit: $file_name may hold secrets. Agents never read or write secrets; ask the user. (.env.example is allowed.)" ;;
esac
case "$file_path" in
  */.ssh/*|*/.aws/*|*/.config/gh/*|*/Keychains/*|*/.netrc|*/.npmrc|*/.pypirc)
    deny_tool_call "Agent kit: $file_path holds credentials. Agents never read or write them; ask the user." ;;
esac

# --- Claude settings and the agent kit: reading is fine, changing is not.
case "$tool_name" in
  Write|Edit|MultiEdit|NotebookEdit)
    case "$file_path" in
      "$HOME/.claude/agent-kit/"*|*/.claude/settings.json|*/.claude/settings.local.json)
        deny_tool_call "Agent kit: agents may not change Claude settings or the agent kit. The user runs the kit's install.sh." ;;
      */.githooks/*|*/.git/hooks/*)
        deny_tool_call "Agent kit: agents may not change git hooks (they run the secret scan and tests before every commit)." ;;
    esac ;;
esac

# --- Kit projects: the distributed rules are written only by the dev-toolkit manager,
# which works from its own session in dev-toolkit (not a kit project).
case "$file_path" in
  /*) absolute_path="$file_path" ;;
  *) absolute_path="${CLAUDE_PROJECT_DIR:-$(pwd)}/$file_path" ;;
esac
if project_uses_agent_kit; then
  case "$tool_name" in
    Write|Edit|MultiEdit|NotebookEdit)
      case "$absolute_path" in
        */.agent/rules/*|*/.agent/rules|*/.agent/rules-incoming/*|*/.agent/rules-incoming)
          deny_tool_call "Agent kit: .agent/rules/ is a copy of dev-toolkit's rules and only the manager writes it (through .agent/rules-incoming/ and take-rules.sh). To change a rule, propose it in the daily review." ;;
      esac
      # The kit's own files in the project: the reviewer's guard and instructions, the
      # agents, the skills and the project rules. The review diff leaves them out, so an
      # agent that changed them would weaken the reviewer unseen. The user edits them.
      case "$absolute_path" in
        "$CLAUDE_PROJECT_DIR"/.claude/hooks/*|"$CLAUDE_PROJECT_DIR"/.claude/agents/*|"$CLAUDE_PROJECT_DIR"/.claude/skills/*|"$CLAUDE_PROJECT_DIR"/CLAUDE.md)
          deny_tool_call "Agent kit: the project's .claude/hooks/, .claude/agents/, .claude/skills/ and CLAUDE.md are the kit's own files. Agents may not change them; the user does. Propose the change in the daily review." ;;
      esac ;;
  esac
fi

exit 0

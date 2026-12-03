#!/bin/bash
# PreToolUse hook for Read, Write, Edit, MultiEdit and NotebookEdit, in EVERY project.
#
# Agents never read or write secrets, and never change Claude's settings or the
# agent kit (that would let them switch off their own guards).
#
# Every check sees the real path (links followed, ".." gone), so a path that only looks
# different, like ~/.claude/../.claude/agent-kit/state/usage.json, is still caught.

source "$HOME/.claude/agent-kit/lib/common.sh"

hook_input=$(cat)
tool_name=$(jq -r '.tool_name // ""' <<<"$hook_input")
file_path=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$hook_input")
[ -n "$file_path" ] || exit 0

real_path=$(resolve_path "$file_path")
real_home=$(resolve_path "$HOME")
real_project=""
[ -n "$CLAUDE_PROJECT_DIR" ] && real_project=$(resolve_path "$CLAUDE_PROJECT_DIR")

case "$tool_name" in
  Write|Edit|MultiEdit|NotebookEdit) changes_file=yes ;;
  *) changes_file=no ;;
esac

# --- Secrets, for every tool, reading included. Both names count: the one asked for
# and the file it really is, so a link named notes.txt that points to .env is caught.
for checked_path in "$file_path" "$real_path"; do
  file_name=$(basename "$checked_path")
  case "$file_name" in
    .env.example|.env.sample|.env.template) ;;
    .env|.env.*|*.pem|*.key|*.p12|*.pfx|id_rsa*|id_ed25519*|id_ecdsa*|credentials|credentials.json)
      deny_tool_call "Agent kit: $file_name may hold secrets. Agents never read or write secrets; ask the user. (.env.example is allowed.)" ;;
  esac
  case "$checked_path" in
    */.ssh/*|*/.aws/*|*/.config/gh/*|*/Keychains/*|*/.netrc|*/.npmrc|*/.pypirc)
      deny_tool_call "Agent kit: $file_path holds credentials. Agents never read or write them; ask the user." ;;
  esac
done

[ "$changes_file" = yes ] || exit 0

# --- Claude settings and the agent kit: reading is fine, changing is not.
case "$real_path" in
  "$real_home/.claude/agent-kit"|"$real_home/.claude/agent-kit/"*|*/.claude/settings.json|*/.claude/settings.local.json)
    deny_tool_call "Agent kit: agents may not change Claude settings or the agent kit. The user runs the kit's install.sh." ;;
  */.githooks|*/.githooks/*|*/.git/hooks|*/.git/hooks/*)
    deny_tool_call "Agent kit: agents may not change git hooks (they run the secret scan and tests before every commit)." ;;
esac

project_uses_agent_kit || exit 0

# --- Kit projects: the distributed rules are written only by the dev-toolkit manager,
# which works from its own session in dev-toolkit (not a kit project).
case "$real_path" in
  */.agent/rules/*|*/.agent/rules|*/.agent/rules-incoming/*|*/.agent/rules-incoming)
    deny_tool_call "Agent kit: .agent/rules/ is a copy of dev-toolkit's rules and only the manager writes it (through .agent/rules-incoming/ and take-rules.sh). To change a rule, propose it in the daily review." ;;
esac

# --- Kit projects: the user's approval of the task list and done checklist. Only the user
# writes it (approve.sh), so an agent cannot approve its own plan.
case "$real_path" in
  "$real_project"/.agent/approved.md)
    deny_tool_call "Agent kit: .agent/approved.md is the user's approval. Only the user writes it, with ~/.claude/agent-kit/approve.sh. Ask the user to approve." ;;
esac

# --- Kit projects: the kit's own files in the project: the reviewer's guard and
# instructions, the agents, the skills and the project rules. The review diff leaves them
# out, so an agent that changed them would weaken the reviewer unseen. The user edits them.
case "$real_path" in
  "$real_project"/.claude/hooks/*|"$real_project"/.claude/agents/*|"$real_project"/.claude/skills/*|"$real_project"/.claude/commands/*|"$real_project"/CLAUDE.md|"$real_project"/.mcp.json)
    deny_tool_call "Agent kit: the project's .claude/hooks/, agents/, skills/, commands/, .mcp.json and CLAUDE.md are the kit's own files. Agents may not change them; the user does. Propose the change in the daily review." ;;
esac

# --- Kit projects: the files that check the code. Skipping the pre-commit hook gains
# nothing when CI runs them again, unless they are weakened; so the user approves each change.
case "$real_path" in
  "$real_project"/scripts/check.sh|"$real_project"/scripts/scan-secrets.sh|"$real_project"/scripts/requirement-tests.sh|"$real_project"/scripts/check-branch-protection.sh|"$real_project"/scripts/review-diff.sh|"$real_project"/.github/workflows/*)
    ask_user_first "Agent kit: this changes a file that checks the code (${real_path#"$real_project"/}). Approve only if you expect this change." ;;
esac

exit 0

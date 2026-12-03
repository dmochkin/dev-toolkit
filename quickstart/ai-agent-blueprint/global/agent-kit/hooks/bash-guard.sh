#!/bin/bash
# PreToolUse hook for Bash, in EVERY project.
#
# Refuses commands that could publish code, cost money, expose secrets, change the Mac's
# system settings, or switch off the agent kit itself. Asks the user before installs.
# This is a safety net, not a perfect filter: Claude Code's permission rules and
# sandbox are the other layers.

source "$HOME/.claude/agent-kit/lib/common.sh"

hook_input=$(cat)
command_text=$(jq -r '.tool_input.command // ""' <<<"$hook_input")

# A command word counts only at the start or after a separator, so "git log --grep=push"
# is fine but "cd app && git push" is caught.
starts_command='(^|[;&|({`]|\$\(|[[:space:]])'
ends_word='([[:space:];&|)`]|$)'

command_matches() {
  grep -Eq -- "$1" <<<"$command_text"
}

# Succeeds when the command writes to, moves or deletes a path that matches the pattern.
# Naming the path alone is fine: reading it is allowed.
# A writer also counts after a quote, so "bash -c 'rm ...'" is caught.
starts_writer='(^|[;&|({`"'"'"']|\$\(|[[:space:]])'
writer_commands='cp|mv|rm|ln|chmod|truncate|install|rsync|sed[[:space:]]+-i|perl[[:space:]]+-pi'
command_writes_to() {
  local path_pattern="$1"
  command_matches "(>|${starts_writer}tee([[:space:]]+-[^[:space:]]+)*)[[:space:]]*[^[:space:]]*${path_pattern}" \
    || command_matches "${starts_writer}(${writer_commands})([[:space:]][^;&|]*)?${path_pattern}" \
    || { command_matches "${starts_writer}cd([[:space:]][^;&|]*)?${path_pattern}" \
         && command_matches "(>|${starts_writer}(tee|${writer_commands})[[:space:]])"; }
}

# --- Publishing: the user pushes and handles pull requests themself.
# Allows git options before the subcommand, like "git -C app push".
git_options='([[:space:]]+(-C|-c)[[:space:]]+[^[:space:]]+|[[:space:]]+-[^[:space:]]+)*'
if command_matches "${starts_command}git${git_options}[[:space:]]+push${ends_word}"; then
  deny_tool_call "Agent kit: git push is not allowed. Commit locally; the user reviews and pushes."
fi
if command_matches "${starts_command}gh([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+pr${ends_word}"; then
  deny_tool_call "Agent kit: gh pr commands are not allowed. The user creates, approves and merges pull requests."
fi
if command_matches "${starts_command}gh[[:space:]]+api[[:space:]].*(pulls|merge)"; then
  deny_tool_call "Agent kit: pull request API calls are not allowed. The user handles pull requests."
fi

# --- Local main: it changes only through a pull request the user merges on GitHub.
current_branch=$(git -C "${CLAUDE_PROJECT_DIR:-.}" branch --show-current 2>/dev/null)
if [ "$current_branch" = "main" ]; then
  if command_matches "${starts_command}git${git_options}[[:space:]]+(commit|merge|rebase|cherry-pick)${ends_word}" \
     || command_matches "${starts_command}git${git_options}[[:space:]]+reset([[:space:]].*)?[[:space:]]--hard${ends_word}"; then
    deny_tool_call "Agent kit: main changes only through a pull request the user merges. Work on a task branch."
  fi
fi

# --- Git hooks: the pre-commit hook (secret scan + tests) must always run.
if command_matches "${starts_command}git${git_options}[[:space:]]+commit([[:space:]].*)?[[:space:]](--no-verify|-[a-zA-Z]*n[a-zA-Z]*)${ends_word}" \
   || command_matches "${starts_command}git${git_options}[[:space:]]+config([[:space:]].*)?[[:space:]]core\.hooksPath" \
   || command_matches '\.githooks/|\.git/hooks/'; then
  if ! command_matches "^git config core\.hooksPath \.githooks$"; then
    deny_tool_call "Agent kit: skipping or changing git hooks is not allowed. If the pre-commit hook refuses a commit, fix the cause."
  fi
fi

# --- Billing: no API keys, no vendor consoles, nothing outside the subscription.
if command_matches '(API_KEY|AUTH_TOKEN|apiKeyHelper|console\.anthropic\.com|platform\.openai\.com|aistudio\.google\.com)'; then
  deny_tool_call "Agent kit: commands that mention API keys, auth tokens or AI vendor consoles are not allowed. Usage must stay within the subscription; the user handles any app API key."
fi

# --- Secrets: no reading key files, password stores or .env files (.env.example is fine).
# ".env" must look like a file name, so "process.env" in a search is fine.
if command_matches "(^|[[:space:]/\"'=])\\.env(\$|[[:space:]\"';&|)]|\\.(local|production|prod|development|dev|staging|test)([[:space:]\"';&|)]|\$))" \
   || command_matches '(/\.ssh/|/\.aws/|/\.config/gh/|/Keychains/|\.pem\b|id_rsa|id_ed25519)' \
   || command_matches "${starts_command}security[[:space:]]+(find|dump|export)-"; then
  deny_tool_call "Agent kit: this command touches secrets (.env files, keys, credentials or the keychain). Agents never read secrets; ask the user if something needs one."
fi

# --- The Mac itself: no system settings, no admin rights.
system_commands='sudo|su|defaults[[:space:]]+(write|delete|import|rename)|systemsetup|networksetup|scutil[[:space:]]+--set|pmset|csrutil|spctl|launchctl|tccutil|dscl|chsh|softwareupdate|nvram|kextload|kmutil|profiles|osascript|diskutil[[:space:]]+(erase|partition|apfs|unmount)'
if command_matches "${starts_command}(${system_commands})${ends_word}"; then
  deny_tool_call "Agent kit: commands that change macOS system settings or need admin rights are not allowed. Ask the user to do it."
fi
if command_matches '(>|tee[[:space:]]+(-a[[:space:]]+)?)[[:space:]]*/(etc|Library|System|usr)/'; then
  deny_tool_call "Agent kit: writing to system folders is not allowed. Ask the user to do it."
fi

# --- The agent kit and Claude settings: agents must not weaken their own guards.
# Reading is fine; changing, moving or deleting is not. The user runs install.sh.
# A command is refused when it writes to one of these paths, not merely for naming one:
# the manager's notification names the kit and may carry a ">" in its message.
protected_path='\.claude/(settings(\.local)?\.json|agent-kit)'
if command_writes_to "$protected_path"; then
  deny_tool_call "Agent kit: changing Claude settings or the agent kit from a command is not allowed. The user runs the kit's install.sh."
fi

# --- Kit projects: the distributed rules are written only by the dev-toolkit manager.
if project_uses_agent_kit && command_writes_to "(^|[[:space:]/\"'=])\\.agent/rules(-incoming)?(/|[[:space:]\"';&|)]|\$)"; then
  deny_tool_call "Agent kit: .agent/rules/ is a copy of dev-toolkit's rules and only the manager writes it (through .agent/rules-incoming/ and take-rules.sh). To change a rule, propose it in the daily review."
fi

# --- Kit projects: the kit's own files (the reviewer's guard and instructions, agents,
# skills, project rules). The review diff leaves them out, so a change would be unseen.
if project_uses_agent_kit && command_writes_to "(^|[[:space:]/\"'=])(\\.claude/(hooks|agents|skills)|\\.claude([[:space:]\"';&|)]|\$)|CLAUDE\\.md)"; then
  deny_tool_call "Agent kit: the project's .claude/hooks/, .claude/agents/, .claude/skills/ and CLAUDE.md are the kit's own files. Agents may not change them; the user does."
fi

# --- Running code straight from the internet.
if command_matches '(curl|wget)[^|]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z)?sh'; then
  deny_tool_call "Agent kit: piping a download into a shell is not allowed. Ask the user."
fi

# --- Installs: allowed, but only after the user says yes.
install_commands='brew[[:space:]]+(install|reinstall|upgrade|uninstall|tap)|npm[[:space:]]+(i|install|add|ci|uninstall|update)|pnpm[[:space:]]+(i|install|add|update)|yarn[[:space:]]+(add|install|global|upgrade)|pip3?[[:space:]]+install|python3?[[:space:]]+-m[[:space:]]+pip[[:space:]]+install|pipx[[:space:]]+install|gem[[:space:]]+install|cargo[[:space:]]+install|npx'
if command_matches "${starts_command}(${install_commands})${ends_word}"; then
  ask_user_first "Agent kit: this command installs software. Approve only if it is expected."
fi

exit 0

#!/bin/bash
# PreToolUse hook for Bash, in EVERY project.
#
# Refuses commands that could publish code, cost money, expose secrets, change the
# computer's system settings, or switch off the agent kit itself. Asks the user before
# installs, before running downloaded code, and before changes to the files that check
# the code.
# This is a safety net, not a perfect filter: a command can always be spelled in a way
# no pattern foresees. The guarantees sit elsewhere: a push URL that cannot work (set by
# setup-project.sh), branch protection on GitHub, CI that reruns the checks, and Claude
# Code's permission rules and sandbox.

source "$HOME/.claude/agent-kit/lib/common.sh"

hook_input=$(cat)
command_text=$(jq -r '.tool_input.command // ""' <<<"$hook_input")

# A command word counts only at the start or after a separator, so "git log --grep=push"
# is fine but "cd app && git push" is caught.
starts_command='(^|[;&|({`]|\$\(|[[:space:]])'
ends_word='([[:space:];&|)`"'"'"']|$)'

command_matches() {
  grep -Eq -- "$1" <<<"$command_text"
}
command_matches_any_case() {
  grep -Eiq -- "$1" <<<"$command_text"
}

# Succeeds when the command writes to, moves or deletes a path that matches the pattern.
# Naming the path alone is fine: reading it is allowed.
# A writer also counts after a quote, so "bash -c 'rm ...'" is caught.
starts_writer='(^|[;&|({`"'"'"']|\$\(|[[:space:]])'
writer_commands='cp|mv|rm|ln|chmod|chown|truncate|install|rsync|dd|touch|unlink|tee|sed[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-i[^[:space:]]*|perl[[:space:]]+-[a-zA-Z]*i[^[:space:]]*'
command_writes_to() {
  local path_pattern="$1"
  command_matches "(>|${starts_writer}tee([[:space:]]+-[^[:space:]]+)*)[[:space:]]*[^[:space:]]*${path_pattern}" \
    || command_matches "${starts_writer}(${writer_commands})([[:space:]][^;&|]*)?${path_pattern}" \
    || command_matches "${starts_writer}dd[[:space:]][^;&|]*of=[^[:space:]]*${path_pattern}" \
    || { command_matches "${starts_writer}cd([[:space:]][^;&|]*)?${path_pattern}" \
         && command_matches "(>|${starts_writer}(${writer_commands})([[:space:]]|$))"; }
}
command_has_writer() {
  command_matches "${starts_writer}(${writer_commands})([[:space:]]|$)"
}

# git and gh also count when called by a path (/usr/bin/git) or with quotes or a backslash.
command_prefix='["'"'"'\\]*([^[:space:];&|"'"'"']*/)?'
git_word="${starts_command}${command_prefix}git[\"']*"
gh_word="${starts_command}${command_prefix}gh[\"']*"
# git options before the subcommand, like "git -C app push" or "git --work-tree . push".
git_options='([[:space:]]+(-C|-c|--work-tree|--git-dir|--namespace|--exec-path|--config-env|--super-prefix)[[:space:]]+[^[:space:]]+|[[:space:]]+-[^[:space:]]+)*'
git_command="${git_word}${git_options}[[:space:]]+"

# --- Publishing: the user pushes and handles pull requests themself.
# setup-project.sh also sets a push URL that cannot work, which stops pushes this misses.
if command_matches "${git_command}push${ends_word}"; then
  deny_tool_call "Agent kit: git push is not allowed. Commit locally; the user reviews and pushes."
fi
if command_matches_any_case "${git_command}(remote([[:space:]]+-[^[:space:]]+)*[[:space:]]+(add|set-url|rename)|config.*(pushurl|pushinsteadof|insteadof|alias\.))" \
   || command_matches_any_case "${git_word}([[:space:]].*)?[[:space:]]-c[[:space:]]+[^[:space:]]*(pushurl|insteadof|alias\.)"; then
  deny_tool_call "Agent kit: changing git remotes, push URLs or aliases is not allowed. The user sets up remotes and pushes."
fi
gh_options='([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*'
if command_matches "${gh_word}${gh_options}[[:space:]]+pr${ends_word}"; then
  deny_tool_call "Agent kit: gh pr commands are not allowed. The user creates, approves and merges pull requests."
fi
if command_matches "${gh_word}${gh_options}[[:space:]]+(repo[[:space:]]+(create|fork|edit|delete|rename|sync|archive)|gist|release[[:space:]]+(create|upload|edit|delete)|secret|variable|workflow[[:space:]]+(run|enable|disable))${ends_word}"; then
  deny_tool_call "Agent kit: gh commands that publish code or change a repository on GitHub are not allowed. The user does that."
fi
# gh api reads by default; it writes with a method other than GET, or with fields.
if command_matches "${gh_word}${gh_options}[[:space:]]+api[[:space:]].*(pulls|merge)" \
   || command_matches "${gh_word}${gh_options}[[:space:]]+api([[:space:]].*)?[[:space:]](-X|--method)[[:space:]=]*[\"']?(POST|PUT|PATCH|DELETE)" \
   || command_matches "${gh_word}${gh_options}[[:space:]]+api([[:space:]].*)?[[:space:]](-f|-F|--field|--raw-field|--input)${ends_word}"; then
  deny_tool_call "Agent kit: gh api calls that write, or that touch pull requests, are not allowed. The user handles pull requests and repository changes."
fi

# --- Local main: it changes only through a pull request the user merges on GitHub.
# Moving main from another branch is refused anywhere.
if command_matches "${git_command}branch([[:space:]]+[^[:space:]]+)*[[:space:]]+(-f|--force|-M|-D|-m|-C|-c|--delete|--move|--copy)([[:space:]]+[^[:space:]]+)*[[:space:]]+main${ends_word}" \
   || command_matches "${git_command}branch[[:space:]]+(-f|--force|-M|-D|-m|-C|-c|--delete|--move|--copy)${ends_word}.*[[:space:]]main${ends_word}" \
   || command_matches "${git_command}update-ref([[:space:]]+-[^[:space:]]+)*[[:space:]]+(refs/heads/)?main${ends_word}" \
   || command_matches "${git_command}(fetch|pull)[[:space:]].*:(refs/heads/)?main${ends_word}" \
   || command_matches "${git_command}(checkout|switch)[[:space:]]+(-[^[:space:]]+[[:space:]]+)*(-B|-C|--force-create)[[:space:]]+main${ends_word}"; then
  deny_tool_call "Agent kit: main changes only through a pull request the user merges. Moving main from another branch is not allowed."
fi
# On main, or switching to it in the same command: no commits, merges or other changes.
current_branch=$(git -C "${CLAUDE_PROJECT_DIR:-.}" branch --show-current 2>/dev/null)
if [ "$current_branch" = "main" ] \
   || command_matches "${git_command}(checkout|switch)([[:space:]]+-[^[:space:]]+)*[[:space:]]+main${ends_word}"; then
  if command_matches "${git_command}(commit|merge|rebase|cherry-pick|revert|am|apply[[:space:]].*--index|stash[[:space:]]+(pop|apply))${ends_word}" \
     || command_matches "${git_command}reset([[:space:]].*)?[[:space:]]--(hard|soft|mixed|keep|merge)${ends_word}" \
     || { command_matches "${git_command}pull${ends_word}" && ! command_matches "${git_command}pull([[:space:]]+[^;&|[:space:]]+)*[[:space:]]+--ff-only${ends_word}"; }; then
    deny_tool_call "Agent kit: main changes only through a pull request the user merges. Work on a task branch (git pull --ff-only is fine on main)."
  fi
fi

# --- Git hooks: the pre-commit hook (secret scan + tests) must always run.
# A commit message may say anything, so "-n" is looked for outside the message.
message_left_out=$(sed -E "s/(-[a-zA-Z]*m|--message)(=|[[:space:]]+)(\"[^\"]*\"|'[^']*'|[^[:space:]]+)/\\1 MESSAGE/g" <<<"$command_text")
if grep -Eq -- "${git_command}commit([[:space:]].*)?[[:space:]](--no-verify|--no-v[a-z]*|-[a-zA-Z]*n[a-zA-Z]*)${ends_word}" <<<"$message_left_out" \
   || command_matches_any_case 'core\.hookspath|GIT_CONFIG_(COUNT|KEY_|VALUE_|PARAMETERS|GLOBAL|SYSTEM)|GIT_CONFIG=' \
   || command_matches '\.githooks|\.git/hooks|\.git[/[:space:]"'"'"'].*hooks'; then
  if ! command_matches "^git config core\.hooksPath \.githooks$"; then
    deny_tool_call "Agent kit: skipping or changing git hooks is not allowed. If the pre-commit hook refuses a commit, fix the cause."
  fi
fi

# --- Billing: no API keys, no vendor consoles, nothing outside the subscription.
# Searching code for a key's name is fine; setting, exporting or reading its value is not.
key_name='[A-Za-z0-9_]*(API_KEY|AUTH_TOKEN)[A-Za-z0-9_]*'
if command_matches "(${starts_command}${key_name}=|export[[:space:]]+([^;&|]*[[:space:]])?${key_name}|\\\$\\{?${key_name})" \
   || command_matches '(apiKeyHelper|console\.anthropic\.com|platform\.openai\.com|aistudio\.google\.com)'; then
  deny_tool_call "Agent kit: commands that set or read API keys or auth tokens, or open AI vendor consoles, are not allowed. Usage must stay within the subscription; the user handles any app API key."
fi

# --- Secrets: no reading key files, password stores, .env files (.env.example is fine)
# or the environment.
# ".env" must look like a file name, so "process.env" in a search is fine.
env_examples_left_out=$(sed -E 's/\.env\.(example|sample|template)//g' <<<"$command_text")
if grep -Eq -- "(^|[[:space:]/\"'=])\\.env(\\.[A-Za-z0-9_.-]+)?(\$|[[:space:]\"';&|)<>])" <<<"$env_examples_left_out" \
   || grep -Eq -- "(^|[[:space:]/\"'=])\\.e(n|nv)?[*?[]" <<<"$env_examples_left_out" \
   || command_matches '(/\.ssh/|/\.aws/|/\.config/gh/|/Keychains/|\.pem\b|id_rsa|id_ed25519|/proc/[^/[:space:]]+/environ)' \
   || command_matches "${starts_command}security[[:space:]]+(find|dump|export)-" \
   || command_matches "${starts_command}(printenv|export[[:space:]]+-p|declare[[:space:]]+-[a-zA-Z]*x|compgen[[:space:]]+-e)${ends_word}" \
   || command_matches "${starts_command}env[[:space:]]*(\$|[;&|)])" \
   || command_matches "${starts_command}(e|f)?grep[[:space:]]([^;&|]*[[:space:]])?(-[a-zA-Z]*[rR][a-zA-Z]*|--recursive|--dereference-recursive)[[:space:]]([^;&|]*[[:space:]])?(\\.|\\./|~|~/|/|\\\$HOME|\\\$\\{HOME\\})([[:space:];&|)]|\$)" \
   || command_matches "${starts_command}rg[[:space:]]([^;&|]*[[:space:]])?(-[a-zA-Z]*u[a-zA-Z]*|--no-ignore[^[:space:]]*|--hidden|--unrestricted)([[:space:]]|\$)"; then
  deny_tool_call "Agent kit: this command could read secrets (.env files, keys, credentials, the keychain or the environment). Agents never read secrets; search inside a source folder, or use git grep (it reads only tracked files), and ask the user if something needs a secret."
fi

# --- The computer itself: no system settings, no admin rights, no scheduled jobs.
system_commands='sudo|su|doas|pkexec|defaults[[:space:]]+(write|delete|import|rename)|systemsetup|networksetup|scutil[[:space:]]+--set|pmset|csrutil|spctl|launchctl|tccutil|dscl|chsh|softwareupdate|nvram|kextload|kmutil|profiles[[:space:]]+(-[A-Za-z]|install|remove|renew|sync|validate)|osascript|diskutil[[:space:]]+(erase|partition|apfs|unmount)|systemctl|ufw|iptables|ip6tables|nft|firewall-cmd|crontab|useradd|userdel|usermod|groupadd|passwd|visudo|modprobe|insmod|rmmod|sysctl[[:space:]]+-w|update-alternatives|timedatectl|hostnamectl'
# Only where a command starts (after a separator, inside bash -c '...', or after a wrapper such as env or
# xargs), so "grep -n passwd src/auth.py" is not taken for the passwd command.
command_position='(^|[;&|({`]|\$\(|(-c|eval)[[:space:]]+["'"'"'])[[:space:]]*(([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|env|command|exec|nohup|time|nice|xargs|builtin)[[:space:]]+)*([^[:space:];&|"'"'"']*/)?'
if command_matches "${command_position}(${system_commands})${ends_word}"; then
  deny_tool_call "Agent kit: commands that change system settings, schedule jobs or need admin rights are not allowed. Ask the user to do it."
fi
if command_matches '(>|tee[[:space:]]+(-a[[:space:]]+)?)[[:space:]]*/(etc|Library|System|usr|boot|lib|opt|var/spool/cron)/'; then
  deny_tool_call "Agent kit: writing to system folders is not allowed. Ask the user to do it."
fi

# --- The agent kit and Claude settings: agents must not weaken their own guards.
# Reading is fine; changing, moving or deleting is not. The user runs install.sh.
# A path can hide behind a variable or a glob (K=~/.claude; rm $K/agent-kit/x), so any
# writer in a command that names ~/.claude, the kit or a settings file is refused.
protected_path='\.claude/(settings(\.local)?\.json|agent-kit)'
names_protected_path="(~/\\.claude|HOME\\}?/\\.claude|${HOME//./\\.}/\\.claude|\\.claude/(agent-kit|settings)|\\.claude/[^/[:space:]]*[*?[])"
if command_writes_to "$protected_path" \
   || { command_matches "$names_protected_path" && command_has_writer; }; then
  deny_tool_call "Agent kit: changing Claude settings or the agent kit from a command is not allowed. The user runs the kit's install.sh."
fi

# --- Kit projects: the distributed rules are written only by the dev-toolkit manager.
if project_uses_agent_kit && command_writes_to "(^|[[:space:]/\"'=])\\.agent/rules(-incoming)?(/|[[:space:]\"';&|)]|\$)"; then
  deny_tool_call "Agent kit: .agent/rules/ is a copy of dev-toolkit's rules and only the manager writes it (through .agent/rules-incoming/ and take-rules.sh). To change a rule, propose it in the daily review."
fi

# --- Kit projects: the user's approval. Only the user writes it, from their own terminal.
if command_matches "agent-kit/approve\.sh" \
   || { project_uses_agent_kit && command_writes_to "(^|[[:space:]/\"'=])\.agent/approved\.md"; }; then
  deny_tool_call "Agent kit: approving the task list and done checklist is the user's step (bash ~/.claude/agent-kit/approve.sh, from their own terminal). Ask the user."
fi

# --- Kit projects: the kit's own files (the reviewer's guard and instructions, agents,
# skills, project rules). The review diff leaves them out, so a change would be unseen.
kit_files="(^|[[:space:]/\"'=])(\\.claude/(hooks|agents|skills|commands)|\\.claude([[:space:]\"';&|)]|\$)|CLAUDE\\.md|\\.mcp\\.json)"
if project_uses_agent_kit && command_writes_to "$kit_files"; then
  deny_tool_call "Agent kit: the project's .claude/hooks/, agents/, skills/, commands/, .mcp.json and CLAUDE.md are the kit's own files. Agents may not change them; the user does."
fi
# git writes files too: restoring a kit file from another commit replaces it.
if project_uses_agent_kit && command_matches "${git_command}(restore|checkout)[[:space:]][^;&|]*${kit_files}"; then
  deny_tool_call "Agent kit: this git command would replace the kit's own files (.claude/, CLAUDE.md, .mcp.json). Agents may not change them; the user does."
fi

# --- Running code straight from the internet.
downloader="${starts_command}(curl|wget)${ends_word}"
if command_matches "(curl|wget)[^|]*\\|[[:space:]]*(sudo[[:space:]]+)?(ba|z|da|fi)?sh${ends_word}" \
   || command_matches "${starts_command}((ba|z|da)?sh|source|eval|\\.)[[:space:]]+([^;&|]*[[:space:]])?[\"']?(<\\(|\\\$\\()[[:space:]]*(curl|wget)"; then
  deny_tool_call "Agent kit: running a download straight in a shell is not allowed. Ask the user."
fi
if command_matches "$downloader" \
   && command_matches "${starts_command}((ba|z|da)?sh|source|chmod|python3?|node|perl|ruby|\\.)[[:space:]]"; then
  ask_user_first "Agent kit: this command downloads something and runs code in the same go. Approve only if you trust the source."
fi

# --- Kit projects: the files that check the code. CI reruns them, so a weaker check is
# the one way left to get bad code through; the user approves each change.
if project_uses_agent_kit && command_writes_to "(^|[[:space:]/\"'=])(scripts/(check|scan-secrets|requirement-tests|check-branch-protection|review-diff)\\.sh|\\.github/workflows)"; then
  ask_user_first "Agent kit: this command changes a file that checks the code (scripts/check.sh, scan-secrets.sh, requirement-tests.sh, check-branch-protection.sh, review-diff.sh or .github/workflows/). Approve only if you expect this change."
fi
# A patch names no file on the command line, so it could change any of them.
if project_uses_agent_kit && command_matches "(${starts_command}patch|${git_command}apply)${ends_word}"; then
  ask_user_first "Agent kit: this command applies a patch, which can change any file, the kit's and the checks' included. Approve only if you expect this change."
fi

# --- Installs: allowed, but only after the user says yes.
install_commands='brew[[:space:]]+(install|reinstall|upgrade|uninstall|tap)|npm[[:space:]]+(i|install|add|ci|uninstall|update)|pnpm[[:space:]]+(i|install|add|update)|yarn[[:space:]]+(add|install|global|upgrade)|pip3?[[:space:]]+install|python3?[[:space:]]+-m[[:space:]]+pip[[:space:]]+install|pipx[[:space:]]+install|uv[[:space:]]+(add|pip[[:space:]]+install|tool[[:space:]]+install)|gem[[:space:]]+install|cargo[[:space:]]+install|go[[:space:]]+install|npx|docker[[:space:]]+(image[[:space:]]+)?pull|(apt|apt-get|dnf|yum|zypper|pacman|apk|snap|flatpak)[[:space:]]+([^;&|]*[[:space:]])?(install|add|remove|purge|upgrade|update|-S[a-z]*|refresh)'
if command_matches "${starts_command}(${install_commands})${ends_word}"; then
  ask_user_first "Agent kit: this command installs software. Approve only if it is expected."
fi

exit 0

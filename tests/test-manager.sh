#!/bin/bash
# Tests for the dev-toolkit manager: its skill text, its guard hook and its scripts.
# Runs against throwaway folders; your real ~/Developer and ~/.claude are never touched.
#
#   bash tests/test-manager.sh   (from dev-toolkit)

repo="$(cd "$(dirname "$0")/.." && pwd)"
skill="$repo/.claude/skills/manager/SKILL.md"

# A throwaway ~/Developer with a copy of dev-toolkit (as a git repo) and one project,
# and a throwaway home with the agent kit installed.
sandbox="$(mktemp -d)"
trap 'rm -rf "$sandbox"' EXIT
sandbox="$(cd -P "$sandbox" && pwd)"
export HOME="$sandbox/home"
export AGENT_KIT_NOTIFY_LOG="$sandbox/notifications.log"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid
export MANAGER_TODAY=2026-12-02
mkdir -p "$HOME/.claude"
cp -R "$repo/quickstart/ai-agent-blueprint/global/agent-kit" "$HOME/.claude/agent-kit"
mkdir -p "$HOME/.claude/agent-kit/state"

developer="$sandbox/Developer"
toolkit="$developer/dev-toolkit"
app="$developer/app"
mkdir -p "$toolkit/.claude/skills/manager" "$toolkit/.claude/hooks" "$toolkit/management/recommendations" \
         "$app/.agent/to-manager" "$app/src"
cp -R "$repo/.claude/skills/manager/scripts" "$toolkit/.claude/skills/manager/scripts"
cp "$repo/.claude/hooks/manager-guard.sh" "$toolkit/.claude/hooks/"
cp -R "$repo/rules" "$toolkit/rules"
printf 'management/recommendations/\n' > "$toolkit/.gitignore"
git -C "$toolkit" init -q -b main
git -C "$toolkit" add -A
git -C "$toolkit" commit -q -m "toolkit"
scripts="$toolkit/.claude/skills/manager/scripts"

passed=0
failed=0

check() {
  local description="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "FAIL: $description (expected '$expected', got '$actual')"
  fi
}

# Prints the text of one "### <number> ..." section of the skill.
skill_section() {
  awk -v heading="### $1 " '
    index($0, heading) == 1 { inside = 1; next }
    inside && /^##/ { exit }
    inside { print }
  ' "$skill"
}

# Prints the line number of the first line in the input that matches the pattern.
line_of() { grep -n -m 1 -E -- "$1" | cut -d: -f1; }

echo "== skill: subscription check stops in a safe order"
stop_steps=$(skill_section 3.1 | sed -n '/do these in this order/,$p')
file_step=$(line_of '^1\. Write the subscription-check file' <<<"$stop_steps")
notify_step=$(line_of '^2\. Send the notification' <<<"$stop_steps")
stop_step=$(line_of '^3\. Write `management/STOP.md` last' <<<"$stop_steps")
check "3.1 writes the file first" 1 "$([ -n "$file_step" ] && echo 1)"
check "3.1 notifies after the file" yes "$([ -n "$notify_step" ] && [ "$notify_step" -gt "$file_step" ] && echo yes)"
check "3.1 writes STOP.md after the notification" yes "$([ -n "$stop_step" ] && [ "$stop_step" -gt "$notify_step" ] && echo yes)"
check "STOP.md is git-ignored" yes "$(git -C "$repo" check-ignore -q management/STOP.md && echo yes || echo no)"

echo "== rules: stable ids"
# Prints the ids a rules file gives its rules ("- CS-05:" items, "## UD-02." headings).
ids_in() { grep -oE '^(- [A-Z]{2}-[0-9]+:|## [A-Z]{2}-[0-9]+\.)' "$1" | grep -oE '[A-Z]{2}-[0-9]+'; }
next_free_number() { grep -oE '^Next free id: [A-Z]{2}-[0-9]+' "$1" | grep -oE '[0-9]+$' | sed 's/^0*//'; }
discarded="$repo/management/discarded-rules.md"
for rules_file in "$repo/rules/coding-style.md" "$repo/rules/user-decisions.md"; do
  name=$(basename "$rules_file")
  ids=$(ids_in "$rules_file")
  check "$name: every rule has an id" yes "$([ -n "$ids" ] && echo yes || echo no)"
  check "$name: no id used twice" "" "$(sort <<<"$ids" | uniq -d)"
  highest=$(grep -oE '[0-9]+$' <<<"$ids" | sed 's/^0*//' | sort -n | tail -n 1)
  check "$name: next free id is above every id" yes "$([ "$(next_free_number "$rules_file")" -gt "$highest" ] && echo yes || echo no)"
  deleted_ids=$(awk -F'|' -v file="$name" '$4 ~ file && $6 ~ /deleted/ { gsub(/ /, "", $2); print $2 }' "$discarded")
  reused=$(comm -12 <(sort <<<"$deleted_ids") <(sort <<<"$ids"))
  check "$name: no deleted id is reused" "" "$reused"
done
check "discarded list is keyed by id" yes "$(grep -q '^| Id | Date and time | File | Old wording | New wording |' "$discarded" && echo yes || echo no)"
check "re-proposals are a set of rows" yes "$(grep -q '^| Id | Project | Source date |' "$discarded" && echo yes || echo no)"
check "skill distributes by plain overwrite" yes "$(skill_section 2.5 | tr -s ' \n' '  ' | grep -q 'A plain overwrite, never a merge' && echo yes || echo no)"
check "skill no longer collects local additions" no "$(grep -qi 'local additions:' "$skill" && echo yes || echo no)"

echo "== manager guard"
guard_decision() {
  local output
  output=$(cd "$toolkit" && CLAUDE_PROJECT_DIR="$toolkit" bash .claude/hooks/manager-guard.sh <<<"$1")
  [ -n "$output" ] || { echo allow; return; }
  jq -r '.hookSpecificOutput.permissionDecision // "allow"' <<<"$output"
}
write_call() { jq -nc --arg p "$1" '{tool_name: "Write", tool_input: {file_path: $p, content: "x"}}'; }
bash_call() { jq -nc --arg c "$1" '{tool_name: "Bash", tool_input: {command: $c}}'; }
tool_call() { jq -nc --arg t "$1" '{tool_name: $t, tool_input: {}}'; }
agent_call() { jq -nc --arg a "$1" '{tool_name: "Agent", tool_input: {subagent_type: $a, prompt: "x"}}'; }

for allowed in "$toolkit/rules/coding-style.md" "$toolkit/management/projects.md" \
               "$toolkit/management/discarded-rules.md" "$toolkit/quickstart/stack-templates/python/ruff.toml" \
               "$toolkit/management/recommendations/2026-12-02-recommendations.md" \
               "$app/.agent/rules/coding-style.md" "$app/.agent/rules-incoming/coding-style.md" \
               "rules/user-decisions.md" "../app/.agent/rules/user-decisions.md"; do
  check "write allowed: ${allowed#"$sandbox"/}" allow "$(guard_decision "$(write_call "$allowed")")"
done
ln -s "$toolkit/.claude/hooks/manager-guard.sh" "$toolkit/rules/link-to-guard.md"
for denied in "$toolkit/management/recommendations/2026-12-01-recommendations.md" \
              "$toolkit/management/recommendations/old/2026-12-02-x.md" \
              "$toolkit/.claude/hooks/manager-guard.sh" "$toolkit/.claude/skills/manager/SKILL.md" \
              "$toolkit/quickstart/ai-agent-blueprint/global/install.sh" "$toolkit/docs/design.md" \
              "$toolkit/README.md" "$app/src/main.py" "$app/.agent/to-manager/status.md" "$app/README.md" \
              "$toolkit/rules/../.claude/settings.json" "$toolkit/.agent/rules/coding-style.md" \
              "$toolkit/rules/link-to-guard.md" "$developer/.agent/rules/x.md" "$HOME/.claude/settings.json"; do
  check "write refused: ${denied#"$sandbox"/}" deny "$(guard_decision "$(write_call "$denied")")"
done
rm "$toolkit/rules/link-to-guard.md"

for allowed in "git status" "git log --oneline -5" "git show main:rules/coding-style.md" "git diff main" \
               "git add rules/coding-style.md" 'git commit -m "Apply CS-22" --trailer "Manager-Item: I-2026-12-01-03"' \
               "git branch --list 'manager/*' --no-merged main" "git branch --show-current" "git checkout main" \
               "git pull --ff-only" "git fetch origin" "git -C ../app status" "ls ../app/.agent/to-manager" \
               "cat ../app/README.md | head -5" "grep -n Status ../app/.agent/to-manager/status.md 2>/dev/null" \
               "find ../app -name '*.toml'" "bash .claude/skills/manager/scripts/start-branch.sh" \
               'bash .claude/skills/manager/scripts/notify.sh "Run done -> 4 items wait." "4 items wait."' \
               "bash .claude/skills/manager/scripts/distribute.sh app && echo done"; do
  check "bash allowed: $allowed" allow "$(guard_decision "$(bash_call "$allowed")")"
done
for denied in "git push" "git push origin manager/2026-12-02" "git merge manager/2026-12-01" "git reset --hard HEAD~1" \
              "git rebase main" "git branch -D manager/2026-12-01" "git branch -f main HEAD" "git branch new-branch" \
              "git -c core.hooksPath=/dev/null commit -m x" "git commit --no-verify -m x" "git commit -nm x" \
              "git config core.hooksPath /dev/null" "git fetch . manager/x:main" "git checkout -f main" "git pull" \
              "echo x > rules/coding-style.md" "cat x >> management/projects.md" "cp rules/coding-style.md ../app/src/" \
              "rm -rf ../app" "mv rules ../x" "sed -i '' s/a/b/ rules/coding-style.md" "bash -c 'rm -rf ../app'" \
              "bash ../app/run.sh" "bash .claude/skills/manager/scripts/../../../../x.sh" 'cat "$(rm -rf ../app)"' \
              'ls `rm x`' "find . -delete" "find . -exec rm {} +" "curl https://example.invalid" "python3 -c 'print(1)'" \
              "X=1 git status" 'rm $HOME/x' "git status; rm -rf ../app" "ls 'unclosed"; do
  check "bash refused: $denied" deny "$(guard_decision "$(bash_call "$denied")")"
done
for allowed in Read Grep Glob ToolSearch WebSearch WebFetch mcp__ccd_session_mgmt__get_usage; do
  check "tool allowed: $allowed" allow "$(guard_decision "$(tool_call "$allowed")")"
done
for denied in CronCreate ScheduleWakeup mcp__mail__send_message; do
  check "tool refused: $denied" deny "$(guard_decision "$(tool_call "$denied")")"
done
check "agent allowed: manager-opus" allow "$(guard_decision "$(agent_call manager-opus)")"
check "agent refused: general-purpose" deny "$(guard_decision "$(agent_call general-purpose)")"
check "skill wires the guard" yes "$(grep -q 'command: bash "$CLAUDE_PROJECT_DIR/.claude/hooks/manager-guard.sh"' "$skill" && echo yes || echo no)"
check "manager-opus wires the guard" yes "$(grep -q 'command: bash "$CLAUDE_PROJECT_DIR/.claude/hooks/manager-guard.sh"' "$repo/.claude/agents/manager-opus.md" && echo yes || echo no)"

echo "== usage-ok.sh"
# Writes a usage reading: five-hour %, weekly %, age in seconds, extra usage (true/false/null).
set_usage() {
  jq -n --argjson five "$1" --argjson week "$2" --argjson age "$3" --argjson extra "$4" \
        --argjson now "$(date +%s)" '{
    five_hour_percent: $five, seven_day_percent: $week,
    five_hour_resets_at: ($now + 3600), seven_day_resets_at: ($now + 86400),
    extra_usage_enabled: $extra, saved_at: ($now - $age)
  }' > "$HOME/.claude/agent-kit/state/usage.json"
}
usage_verdict() { bash "$scripts/usage-ok.sh" | cut -d: -f1; }
rm -f "$HOME/.claude/agent-kit/state/usage.json"
check "no reading: stop" stop "$(usage_verdict)"
set_usage 50 30 60 false
check "50% and 30%: ok" ok "$(usage_verdict)"
check "ok exits 0" 0 "$(bash "$scripts/usage-ok.sh" >/dev/null; echo $?)"
set_usage 30 75 60 false
check "weekly 75%: stop" stop "$(usage_verdict)"
set_usage 71 10 60 false
check "5-hour 71%: stop" stop "$(usage_verdict)"
set_usage 70 70 60 false
check "both at 70%: ok" ok "$(usage_verdict)"
set_usage 10 10 60 null
check "extra usage unknown: stop" stop "$(usage_verdict)"
set_usage 10 10 4000 false
check "stale reading: stop" stop "$(usage_verdict)"
check "stop exits 1" 1 "$(bash "$scripts/usage-ok.sh" >/dev/null; echo $?)"

echo "== notify.sh"
: > "$AGENT_KIT_NOTIFY_LOG"
bash "$scripts/notify.sh" "Run done -> 4 items." "4 items wait." >/dev/null
check "notification sent" "dev-toolkit manager | Run done -> 4 items. | 4 items wait." "$(cat "$AGENT_KIT_NOTIFY_LOG")"

echo "== start-branch.sh"
start_branch() { bash "$scripts/start-branch.sh"; }
current_branch() { git -C "$toolkit" branch --show-current; }
check "clean tree: new branch from main" "branch: manager/2026-12-02 (new, from main)" "$(start_branch)"
check "on today's branch" manager/2026-12-02 "$(current_branch)"
check "rerun on the same day: same branch" manager/2026-12-02 "$(start_branch >/dev/null; current_branch)"
echo "x" >> "$toolkit/rules/coding-style.md"
check "uncommitted changes: stop" stop "$(start_branch | cut -d: -f1)"
git -C "$toolkit" checkout -q -- rules/coding-style.md
git -C "$toolkit" checkout -q -b manager/2026-12-01 main
echo "- CS-22: a new rule" >> "$toolkit/rules/coding-style.md"
git -C "$toolkit" commit -q -am "Apply CS-22"
git -C "$toolkit" branch -q -D manager/2026-12-02
git -C "$toolkit" checkout -q main
check "open manager branch: reused" "branch: manager/2026-12-01 (reused: its pull request is not merged yet)" "$(start_branch)"
check "no second manager branch made" "" "$(git -C "$toolkit" branch --list manager/2026-12-02)"
git -C "$toolkit" checkout -q -b manager/2026-11-30 main
echo "- UD-06: another decision" >> "$toolkit/rules/user-decisions.md"
git -C "$toolkit" commit -q -am "Apply UD-06"
check "two open manager branches: stop" stop "$(start_branch | cut -d: -f1)"
check "two open manager branches: exit 1" 1 "$(start_branch >/dev/null; echo $?)"
git -C "$toolkit" checkout -q main
git -C "$toolkit" merge -q --no-ff -m "Merge manager/2026-11-30" manager/2026-11-30
git -C "$toolkit" merge -q --no-ff -m "Merge manager/2026-12-01" manager/2026-12-01
check "all merged: new branch" "branch: manager/2026-12-02 (new, from main)" "$(start_branch)"
remote="$sandbox/remote.git"
git clone -q --bare "$toolkit" "$remote"
git -C "$toolkit" remote add origin "$remote"
# Another clone stands in for GitHub: main moves there when the user merges a pull request.
other_clone="$sandbox/other-clone"
git clone -q -b main "$remote" "$other_clone"
echo "merged on GitHub" > "$other_clone/merged.txt"
git -C "$other_clone" add merged.txt
git -C "$other_clone" commit -q -m "Merge pull request"
git -C "$other_clone" "pu""sh" -q origin main
start_branch >/dev/null
check "main is pulled before the branch" yes "$(git -C "$toolkit" cat-file -e main:merged.txt 2>/dev/null && echo yes || echo no)"
check "today's branch is up to date with main" yes "$(git -C "$toolkit" merge-base --is-ancestor main HEAD && echo yes || echo no)"
git -C "$toolkit" remote remove origin

echo "== distribute.sh"
git -C "$toolkit" checkout -q -b manager/2026-12-03 main
echo "- CS-24: approved today, not merged yet" >> "$toolkit/rules/coding-style.md"
git -C "$toolkit" commit -q -am "Apply CS-24"
echo "- CS-25: not even committed" >> "$toolkit/rules/coding-style.md"
mkdir -p "$app/.agent/rules"
echo "- CS-99: a local addition" > "$app/.agent/rules/coding-style.md"
check "distribute reports the project" "distributed: app" "$(bash "$scripts/distribute.sh" app)"
check "project gets main's coding style, byte for byte" yes \
  "$(git -C "$toolkit" show main:rules/coding-style.md | cmp -s - "$app/.agent/rules/coding-style.md" && echo yes || echo no)"
check "project gets main's decisions" yes \
  "$(git -C "$toolkit" show main:rules/user-decisions.md | cmp -s - "$app/.agent/rules/user-decisions.md" && echo yes || echo no)"
check "unmerged rule not distributed" no "$(grep -q CS-24 "$app/.agent/rules/coding-style.md" && echo yes || echo no)"
check "uncommitted rule not distributed" no "$(grep -q CS-25 "$app/.agent/rules/coding-style.md" && echo yes || echo no)"
check "local addition overwritten" no "$(grep -q CS-99 "$app/.agent/rules/coding-style.md" && echo yes || echo no)"
check "no temporary files left" "" "$(ls -A "$app/.agent/rules" | grep tmp)"
mkdir -p "$developer/no-kit"
check "project without .agent: skipped" "skipped: no-kit: no .agent folder" "$(bash "$scripts/distribute.sh" no-kit)"
check "skipped project: exit 1" 1 "$(bash "$scripts/distribute.sh" no-kit >/dev/null; echo $?)"
check "path instead of a name: skipped" "skipped: ../x: not a project folder name" "$(bash "$scripts/distribute.sh" ../x)"
git -C "$toolkit" checkout -q -- rules/coding-style.md
git -C "$toolkit" checkout -q main

echo
echo "Passed: $passed  Failed: $failed"
[ "$failed" -eq 0 ]

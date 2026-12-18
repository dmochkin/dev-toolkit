#!/bin/bash
# Tests for the dev-toolkit manager: its skills' text, its guard hook and its scripts.
# Runs against throwaway folders; your real ~/Developer and ~/.claude are never touched.
#
#   bash tests/test-manager.sh   (from dev-toolkit)

repo="$(cd "$(dirname "$0")/.." && pwd)"
daily="$repo/.claude/skills/manager-daily/SKILL.md"
weekly="$repo/.claude/skills/manager-weekly/SKILL.md"
common="$repo/.claude/manager/common.md"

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
mkdir -p "$toolkit/.claude/manager" "$toolkit/.claude/hooks" "$toolkit/management/recommendations" \
         "$app/.agent/to-manager" "$app/src"
cp -R "$repo/.claude/manager/scripts" "$toolkit/.claude/manager/scripts"
cp "$repo/.claude/hooks/manager-guard.sh" "$toolkit/.claude/hooks/"
cp -R "$repo/rules" "$toolkit/rules"
printf 'management/recommendations/\n' > "$toolkit/.gitignore"
git -C "$toolkit" init -q -b main
git -C "$toolkit" add -A
git -C "$toolkit" commit -q -m "toolkit"
scripts="$toolkit/.claude/manager/scripts"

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

# Prints the text of one "### <number> ..." section of a skill: skill_section <file> <number>.
skill_section() {
  local file="$1"; shift
  awk -v heading="### $1 " '
    index($0, heading) == 1 { inside = 1; next }
    inside && /^##/ { exit }
    inside { print }
  ' "$file"
}

# Prints the line number of the first line in the input that matches the pattern.
line_of() { grep -n -m 1 -E -- "$1" | cut -d: -f1; }

echo "== skill: subscription check stops in a safe order"
stop_steps=$(skill_section "$weekly" 2.1 | sed -n '/do these in this order/,$p')
file_step=$(line_of '^1\. Write the subscription-check file' <<<"$stop_steps")
notify_step=$(line_of '^2\. Send the notification' <<<"$stop_steps")
stop_step=$(line_of '^3\. Write `management/STOP.md` last' <<<"$stop_steps")
check "2.1 writes the file first" 1 "$([ -n "$file_step" ] && echo 1)"
check "2.1 notifies after the file" yes "$([ -n "$notify_step" ] && [ "$notify_step" -gt "$file_step" ] && echo yes)"
check "2.1 writes STOP.md after the notification" yes "$([ -n "$stop_step" ] && [ "$stop_step" -gt "$notify_step" ] && echo yes)"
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
decisions="$repo/rules/user-decisions.md"
for decision in "UD-06. Rules are distributed by plain overwrite" "UD-07. Spec check by requirement ids" \
                "UD-08. The weekly subscription check may stop all work" "UD-09. The kit runs on macOS and Linux" \
                "UD-10. Branch protection on main, checked before work starts" \
                "UD-11. The user reviews code locally, before pushing"; do
  check "decision recorded: $decision" yes "$(grep -qF "## $decision" "$decisions" && echo yes || echo no)"
done
check "every 2026-12-02 decision has a reason" 5 "$(awk '/^## UD-(06|07|08|09|10)\./ { id = $2 } id && /^- Reasons?:/ { n++; id = "" } END { print n }' "$decisions")"
check "UD-11 has a reason" yes "$(awk '/^## UD-11\./ { inside = 1 } inside && /^- Reason/ { print "yes"; exit }' "$decisions")"
check "UD-10 records the GitHub plan" yes "$(grep -q 'user has GitHub Pro' "$decisions" && echo yes || echo no)"
check "Windows is recorded as a future improvement" yes "$(grep -q 'Windows is a future improvement' "$decisions" && echo yes || echo no)"
check "discarded list is keyed by id" yes "$(grep -q '^| Id | Date and time | File | Old wording | New wording |' "$discarded" && echo yes || echo no)"
check "re-proposals are a set of rows" yes "$(grep -q '^| Id | Project | Source date |' "$discarded" && echo yes || echo no)"
check "skill distributes by plain overwrite" yes "$(skill_section "$daily" 2.5 | tr -s ' \n' '  ' | grep -q 'A plain overwrite, never a merge' && echo yes || echo no)"
check "skill no longer collects local additions" no "$(cat "$daily" "$weekly" "$common" | grep -qi 'local additions:' && echo yes || echo no)"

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

# The guard reads the real clock (no date override), so its "today" here is the real date.
guard_today=$(date +%Y-%m-%d)
for allowed in "$toolkit/rules/coding-style.md" "$toolkit/management/projects.md" \
               "$toolkit/management/discarded-rules.md" "$toolkit/quickstart/stack-templates/python/ruff.toml" \
               "$toolkit/management/recommendations/$guard_today-recommendations.md" \
               "$app/.agent/rules-incoming/coding-style.md" \
               "rules/user-decisions.md" "../app/.agent/rules-incoming/user-decisions.md"; do
  check "write allowed: ${allowed#"$sandbox"/}" allow "$(guard_decision "$(write_call "$allowed")")"
done
ln -s "$toolkit/.claude/hooks/manager-guard.sh" "$toolkit/rules/link-to-guard.md"
for denied in "$toolkit/management/recommendations/2000-01-01-recommendations.md" \
              "$toolkit/management/recommendations/old/$guard_today-x.md" \
              "$toolkit/.claude/hooks/manager-guard.sh" "$toolkit/.claude/skills/manager-daily/SKILL.md" \
              "$toolkit/.claude/manager/common.md" \
              "$toolkit/quickstart/ai-agent-blueprint/global/install.sh" "$toolkit/docs/design.md" \
              "$toolkit/README.md" "$app/src/main.py" "$app/.agent/to-manager/status.md" "$app/README.md" \
              "$toolkit/rules/../.claude/settings.json" "$toolkit/.agent/rules/coding-style.md" \
              "$toolkit/rules/link-to-guard.md" "$developer/.agent/rules/x.md" "$HOME/.claude/settings.json" \
              "$app/.agent/rules/coding-style.md" "../app/.agent/rules/user-decisions.md"; do
  check "write refused: ${denied#"$sandbox"/}" deny "$(guard_decision "$(write_call "$denied")")"
done
rm "$toolkit/rules/link-to-guard.md"

for allowed in "git status" "git log --oneline -5" "git show main:rules/coding-style.md" "git diff main" \
               "git add rules/coding-style.md" 'git commit -m "Apply CS-22" --trailer "Manager-Item: I-2026-12-01-03"' \
               "git branch --list 'manager/*' --no-merged main" "git branch --show-current" "git checkout main" \
               "git pull --ff-only" "git fetch origin" "git -C . status" "ls ../app/.agent/to-manager" \
               "cd rules && ls" "sort -u notes.txt" "sort -k2 -n notes.txt" "uniq -c notes.txt" \
               "uniq -f 1 notes.txt" "file notes.txt" "git switch main" \
               "cat ../app/README.md | head -5" "grep -n Status ../app/.agent/to-manager/status.md 2>/dev/null" \
               "find ../app -name '*.toml'" "bash .claude/manager/scripts/start-branch.sh" \
               'bash .claude/manager/scripts/notify.sh "Run done -> 4 items wait." "4 items wait."' \
               "bash .claude/manager/scripts/distribute.sh app && echo done"; do
  check "bash allowed: $allowed" allow "$(guard_decision "$(bash_call "$allowed")")"
done
for denied in "git push" "git push origin manager/2026-12-02" "git merge manager/2026-12-01" "git reset --hard HEAD~1" \
              "git rebase main" "git branch -D manager/2026-12-01" "git branch -f main HEAD" "git branch new-branch" \
              "git -c core.hooksPath=/dev/null commit -m x" "git commit --no-verify -m x" "git commit -nm x" \
              "git config core.hooksPath /dev/null" "git fetch . manager/x:main" "git checkout -f main" "git pull" \
              "echo x > rules/coding-style.md" "cat x >> management/projects.md" "cp rules/coding-style.md ../app/src/" \
              "rm -rf ../app" "mv rules ../x" "sed -i '' s/a/b/ rules/coding-style.md" "bash -c 'rm -rf ../app'" \
              "bash ../app/run.sh" "bash .claude/manager/scripts/../../../../x.sh" 'cat "$(rm -rf ../app)"' \
              'ls `rm x`' "find . -delete" "find . -exec rm {} +" "curl https://example.invalid" "python3 -c 'print(1)'" \
              "X=1 git status" 'rm $HOME/x' "git status; rm -rf ../app" "ls 'unclosed" \
              'git fetch --upload-pack="touch /tmp/pwned; git-upload-pack" .' "git fetch --upload-pack=x ." \
              "git -C ../app checkout ." "git -C ../app add -A" "git -C ../app commit -m x" "git -C ../app status" \
              "sort -o ../app/src/app.py notes.txt" "sort -uo ../app/src/app.py notes.txt" "sort --output=x notes.txt" \
              "sort --compress-program=sh notes.txt" 'sort "-o" x notes.txt' "uniq notes.txt ../app/src/app.py" \
              "git diff --output=../app/src/app.py" 'git diff "--output=../app/src/app.py"' "git log --output=x" \
              "git checkout ." "git checkout rules/coding-style.md" "git checkout main -- rules/coding-style.md" \
              "git switch no-such-branch" "git commit --amend -m x" "git commit --am -m x" "git fetch origin main:main" \
              "git fetch --all" "git diff --ext-diff" "git log -o x" "cd ../app && git checkout ." "cd ../app" "cd" "file -C -m x" \
              "uname -s"; do
  check "bash refused: $denied" deny "$(guard_decision "$(bash_call "$denied")")"
done
# The Bash tool keeps its folder between calls: git is refused when the session is outside dev-toolkit.
bash_call_in() { jq -nc --arg c "$1" --arg d "$2" '{tool_name: "Bash", cwd: $d, tool_input: {command: $c}}'; }
check "git refused in a project's folder" deny "$(guard_decision "$(bash_call_in "git checkout ." "$app")")"
check "git status refused in a project's folder" deny "$(guard_decision "$(bash_call_in "git status" "$app")")"
check "git allowed in a dev-toolkit subfolder" allow "$(guard_decision "$(bash_call_in "git status" "$toolkit/rules")")"
check "reading allowed in a project's folder" allow "$(guard_decision "$(bash_call_in "cat README.md" "$app")")"
check "cd back to dev-toolkit allowed" allow "$(guard_decision "$(bash_call_in "cd $toolkit" "$app")")"

for allowed in Read Grep Glob ToolSearch WebSearch WebFetch mcp__ccd_session_mgmt__get_usage \
               TaskCreate TaskUpdate TaskList TaskGet AskUserQuestion; do
  check "tool allowed: $allowed" allow "$(guard_decision "$(tool_call "$allowed")")"
done
for denied in CronCreate ScheduleWakeup mcp__mail__send_message; do
  check "tool refused: $denied" deny "$(guard_decision "$(tool_call "$denied")")"
done
check "agent allowed: manager-opus" allow "$(guard_decision "$(agent_call manager-opus)")"
check "agent refused: general-purpose" deny "$(guard_decision "$(agent_call general-purpose)")"
for skill in "$daily" "$weekly"; do
  name=$(basename "$(dirname "$skill")")
  check "$name checks the guard first (uname -s)" yes "$(grep -q '0\. Check that the guard is active: run `uname -s`' "$skill" && echo yes || echo no)"
  check "$name wires the guard" yes "$(grep -q 'command: bash "$CLAUDE_PROJECT_DIR/.claude/hooks/manager-guard.sh"' "$skill" && echo yes || echo no)"
  check "$name reads the shared rules" yes "$(grep -q 'Read `.claude/manager/common.md`' "$skill" && echo yes || echo no)"
done
check "N11: the weekly run skips the branch step" no "$(grep -q 'start-branch.sh' "$weekly" && echo yes || echo no)"
check "the daily run starts its branch" yes "$(grep -q 'start-branch.sh' "$daily" && echo yes || echo no)"
check "N10: collect uses history.sh collected" yes "$(skill_section "$daily" 2.4 | grep -q 'history.sh collected' && echo yes || echo no)"
check "N10: rejections come from history.sh" yes "$(skill_section "$daily" 2.4 | grep -q 'history.sh rejected' && echo yes || echo no)"
check "N15: proposals are compared with every old wording" yes "$(skill_section "$daily" 2.4 | grep -q 'history.sh old-wordings' && echo yes || echo no)"
check "N10: the daily file lists what it collected" yes "$(grep -q '^## Collected' "$daily" && echo yes || echo no)"
check "no file points to the old manager skill" "" "$(git -C "$repo" grep -l -e 'skills/manager/' -e '/manager daily' -e '/manager weekly' -- . ':!tests/test-manager.sh' ':!management/recommendations')"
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
echo "- CS-997: approved today, not merged yet" >> "$toolkit/rules/coding-style.md"
git -C "$toolkit" commit -q -am "Apply CS-997"
echo "- CS-998: not even committed" >> "$toolkit/rules/coding-style.md"
mkdir -p "$app/.agent/rules" "$app/.agent/rules-incoming"
echo "rules the running task works under" > "$app/.agent/rules/coding-style.md"
echo "- CS-99: an old staged copy" > "$app/.agent/rules-incoming/coding-style.md"
staged="$app/.agent/rules-incoming"
check "distribute reports the project" "distributed: app" "$(bash "$scripts/distribute.sh" app)"
check "project gets main's coding style, byte for byte" yes \
  "$(git -C "$toolkit" show main:rules/coding-style.md | cmp -s - "$staged/coding-style.md" && echo yes || echo no)"
check "project gets main's decisions" yes \
  "$(git -C "$toolkit" show main:rules/user-decisions.md | cmp -s - "$staged/user-decisions.md" && echo yes || echo no)"
check "unmerged rule not distributed" no "$(grep -q CS-997 "$staged/coding-style.md" && echo yes || echo no)"
check "uncommitted rule not distributed" no "$(grep -q CS-998 "$staged/coding-style.md" && echo yes || echo no)"
check "old staged copy overwritten" no "$(grep -q CS-99 "$staged/coding-style.md" && echo yes || echo no)"
check "rules of the running task untouched" "rules the running task works under" "$(cat "$app/.agent/rules/coding-style.md")"
check "no temporary files left" "" "$(ls -A "$staged" | grep tmp)"
echo "Status: building (since 2026-12-01)" > "$app/.agent/to-manager/status.md"
check "building project still gets its rules" "distributed: app" "$(bash "$scripts/distribute.sh" app)"
mkdir -p "$developer/no-kit"
check "project without .agent: skipped" "skipped: no-kit: no .agent folder" "$(bash "$scripts/distribute.sh" no-kit)"
check "skipped project: exit 1" 1 "$(bash "$scripts/distribute.sh" no-kit >/dev/null; echo $?)"
check "path instead of a name: skipped" "skipped: ../x: not a project folder name" "$(bash "$scripts/distribute.sh" ../x)"
git -C "$toolkit" checkout -q -- rules/coding-style.md
git -C "$toolkit" checkout -q main
git -C "$toolkit" branch -q -D manager/2026-12-03 manager/2026-12-02

echo "== carry-over.sh"
recommendations="$toolkit/management/recommendations"
cat > "$recommendations/2026-11-30-recommendations.md" <<'EOF'
- [x] I-2026-11-30-09 · Ticked in an older file, after it was carried over
EOF
cat > "$recommendations/2026-12-01-recommendations.md" <<'EOF'
# Recommendations 2026-12-01

## Questions
- [x] Q-2026-12-01-01 · Which port? (from app)
  Answer: 8080
- [x] Q-2026-12-01-02 · Ticked, no answer
  Answer:
- [ ] Q-2026-12-01-03 · Still open
  Answer:
- [ ] ~~Q-2026-12-01-04 · Dismissed~~

## Items
- [x] I-2026-12-01-01 · Add a rule (from app, review-t01-20261201.md)
- [x] I-2026-11-30-02 · Committed on main (carried over from 2026-11-30)
- [x] I-2026-12-01-03 · Committed on the open branch
- [ ] I-2026-12-01-04 · Not ticked
- [ ] ~~I-2026-12-01-05 · Struck through~~
- [x] A ticked line with no id
EOF
cat > "$recommendations/2026-11-29-release-check.md" <<'EOF'
- [ ] Q-2026-11-29-01 · An old weekly question
EOF
cat > "$recommendations/2026-12-02-subscription-check.md" <<'EOF'
- [ ] Q-2026-12-02-01 · This week's question
EOF
cat > "$recommendations/2026-12-02-recommendations.md" <<'EOF'
- [x] I-2026-12-02-01 · Today's own file, half written by a run that stopped
EOF
git -C "$toolkit" commit -q --allow-empty -m "Apply I-2026-11-30-02" --trailer "Manager-Item: I-2026-11-30-02"
git -C "$toolkit" checkout -q -b manager/2026-12-02 main
git -C "$toolkit" commit -q --allow-empty -m "Apply I-2026-12-01-03" --trailer "Manager-Item: I-2026-12-01-03"
before=$(cat "$recommendations"/*.md | cksum)
carry_output=$(bash "$scripts/carry-over.sh")
has_line() { grep -qxF -- "$1" <<<"$carry_output" && echo yes || echo no; }
tab=$'\t'
check "reads the latest earlier daily file" yes "$(has_line "source${tab}2026-12-01-recommendations.md")"
check "reads this week's weekly file" yes "$(has_line "source${tab}2026-12-02-subscription-check.md")"
check "reads nothing else" 2 "$(grep -c '^source' <<<"$carry_output")"
check "ticked item: apply" yes "$(has_line "apply${tab}I-2026-12-01-01${tab}Add a rule (from app, review-t01-20261201.md)")"
check "trailer on main: applied" yes "$(has_line "applied${tab}I-2026-11-30-02${tab}Committed on main (carried over from 2026-11-30)")"
check "trailer on the open branch: waiting" yes "$(has_line "waiting${tab}I-2026-12-01-03${tab}Committed on the open branch")"
check "unticked item: carry, same id" yes "$(has_line "carry${tab}I-2026-12-01-04${tab}Not ticked")"
check "struck item: rejected" yes "$(has_line "rejected${tab}I-2026-12-01-05${tab}Struck through")"
check "line without an id: reported" yes "$(has_line "no-id${tab}- [x] A ticked line with no id")"
check "answered question: answer" yes "$(has_line "answer${tab}Q-2026-12-01-01${tab}Which port? (from app)${tab}8080")"
check "ticked question with no answer: carry" yes "$(has_line "carry${tab}Q-2026-12-01-02${tab}Ticked, no answer")"
check "open question: carry" yes "$(has_line "carry${tab}Q-2026-12-01-03${tab}Still open")"
check "struck question: dismissed" yes "$(has_line "dismissed${tab}Q-2026-12-01-04${tab}Dismissed")"
check "weekly question: carry" yes "$(has_line "carry${tab}Q-2026-12-02-01${tab}This week's question")"
check "older daily file ignored" no "$(grep -q I-2026-11-30-09 <<<"$carry_output" && echo yes || echo no)"
check "older weekly file ignored" no "$(grep -q Q-2026-11-29-01 <<<"$carry_output" && echo yes || echo no)"
check "today's own file ignored" no "$(grep -q I-2026-12-02-01 <<<"$carry_output" && echo yes || echo no)"
check "rerun gives the same answer" "$carry_output" "$(bash "$scripts/carry-over.sh")"
check "no file is changed" "$before" "$(cat "$recommendations"/*.md | cksum)"
git -C "$toolkit" commit -q --allow-empty -m "Act on Q-2026-12-01-01" --trailer "Manager-Item: Q-2026-12-01-01"
check "question acted on with a commit: answered" yes \
  "$(grep -qxF "answered${tab}Q-2026-12-01-01${tab}Which port? (from app)${tab}8080" <<<"$(bash "$scripts/carry-over.sh")" && echo yes || echo no)"
git -C "$toolkit" checkout -q main
# N9: a squash merge folds two commits; only the last Manager-Item line is a trailer.
git -C "$toolkit" commit -q --allow-empty -F - <<'MSG'
Manager run 2026-12-01 (#5)

* Apply I-2026-12-01-01: add a rule

Manager-Item: I-2026-12-01-01

* Apply I-2026-11-29-07: something else

Manager-Item: I-2026-11-29-07
MSG
check "N9: git sees only the last id as a trailer" "I-2026-11-29-07" "$(git -C "$toolkit" log -1 --format='%(trailers:key=Manager-Item,valueonly)' | tr -d '\n')"
check "N9: squash merge: the folded id is applied" yes \
  "$(grep -qxF "applied${tab}I-2026-12-01-01${tab}Add a rule (from app, review-t01-20261201.md)" <<<"$(bash "$scripts/carry-over.sh")" && echo yes || echo no)"
git -C "$toolkit" commit -q --allow-empty -m "Talk about I-2026-12-01-04"
check "N9: a message that only names an id is not applied" no \
  "$(grep -q "applied${tab}I-2026-12-01-04" <<<"$(bash "$scripts/carry-over.sh")" && echo yes || echo no)"

echo "== history.sh (N10, N15)"
cat >> "$recommendations/2026-11-30-recommendations.md" <<'EOF'
- [ ] ~~I-2026-11-30-03 · Rejected two days ago~~
- [x] Q-2026-11-30-01 · Old question, answered
  Answer: use port 9000
- [ ] ~~Q-2026-11-30-02 · Old question, dismissed~~

## Collected
- app/.agent/to-manager/daily-reviews/review-t01-20261130.md
EOF
cat >> "$recommendations/2026-12-01-recommendations.md" <<'EOF'

## Collected
- app/.agent/to-manager/daily-reviews/review-t01-20261201.md
- app/.agent/to-manager/retro.md#module-1
EOF
cat >> "$recommendations/2026-12-02-recommendations.md" <<'EOF'
- [ ] ~~I-2026-12-02-09 · Struck today, this run's own file~~

## Collected
- app/.agent/to-manager/daily-reviews/today.md
EOF
history_rejected=$(bash "$scripts/history.sh" rejected)
check "N10: rejected from an older file" yes "$(grep -qxF "rejected${tab}I-2026-11-30-03${tab}Rejected two days ago" <<<"$history_rejected" && echo yes || echo no)"
check "N10: rejected from the latest file" yes "$(grep -qxF "rejected${tab}I-2026-12-01-05${tab}Struck through" <<<"$history_rejected" && echo yes || echo no)"
check "N10: today's file not counted" no "$(grep -q I-2026-12-02-09 <<<"$history_rejected" && echo yes || echo no)"
check "N10: open items not listed" no "$(grep -q I-2026-12-01-04 <<<"$history_rejected" && echo yes || echo no)"
history_questions=$(bash "$scripts/history.sh" questions)
check "N10: an old answer is remembered" yes "$(grep -qxF "answered${tab}Q-2026-11-30-01${tab}Old question, answered${tab}use port 9000" <<<"$history_questions" && echo yes || echo no)"
check "N10: an old dismissal is remembered" yes "$(grep -qxF "dismissed${tab}Q-2026-11-30-02${tab}Old question, dismissed" <<<"$history_questions" && echo yes || echo no)"
check "N10: open questions not listed" no "$(grep -q Q-2026-12-01-03 <<<"$history_questions" && echo yes || echo no)"
history_collected=$(bash "$scripts/history.sh" collected)
check "N10: collected files from every earlier file" 3 "$(grep -c '^collected' <<<"$history_collected")"
check "N10: today's collected files not counted" no "$(grep -q today.md <<<"$history_collected" && echo yes || echo no)"
check "N10: an unknown question is refused" 2 "$(bash "$scripts/history.sh" nonsense >/dev/null 2>&1; echo $?)"
discarded_backup=$(cat "$toolkit/management/discarded-rules.md" 2>/dev/null)
cp "$repo/management/discarded-rules.md" "$toolkit/management/discarded-rules.md"
python3 - "$toolkit/management/discarded-rules.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace("| --- | --- | --- | --- | --- |\n",
              "| --- | --- | --- | --- | --- |\n"
              "| CS-05 | 2026-11-20 10:00 | coding-style.md | Use tabs. | Use 4 spaces. |\n"
              "| CS-09 | 2026-11-21 10:00 | coding-style.md | No type hints. | deleted |\n", 1)
open(p, "w").write(s)
PY
history_old=$(bash "$scripts/history.sh" old-wordings)
check "N15: old wording of a changed rule (id still in the master)" yes "$(grep -qxF "old${tab}CS-05${tab}Use tabs." <<<"$history_old" && echo yes || echo no)"
check "N15: old wording of a removed rule" yes "$(grep -qxF "old${tab}CS-09${tab}No type hints." <<<"$history_old" && echo yes || echo no)"
check "N15: a changed rule's re-proposal is recorded" added "$(bash "$scripts/add-reproposal.sh" CS-05 app 2026-12-01 | head -1)"
printf '%s\n' "$discarded_backup" > "$toolkit/management/discarded-rules.md"
git -C "$toolkit" branch -q -D manager/2026-12-02
rm -f "${recommendations:?}"/*.md
check "no earlier files: nothing to do" "" "$(bash "$scripts/carry-over.sh")"

echo "== add-reproposal.sh"
cp "$repo/management/discarded-rules.md" "$toolkit/management/discarded-rules.md"
discarded_copy="$toolkit/management/discarded-rules.md"
awk '{ print } /^\| --- \| --- \| --- \| --- \| --- \|$/ { print "| CS-03 | 2026-12-01 10:00 | coding-style.md | Old naming rule | deleted |" }' \
  "$discarded_copy" > "$discarded_copy.new" && mv "$discarded_copy.new" "$discarded_copy"
reproposal() { bash "$scripts/add-reproposal.sh" "$@"; }
check "first re-proposal: added" "added|CS-03: proposed again 1 times" "$(reproposal CS-03 app 2026-12-01 | paste -sd'|' -)"
check "same project and date again: not counted" "already recorded|CS-03: proposed again 1 times" "$(reproposal CS-03 app 2026-12-01 | paste -sd'|' -)"
check "another project: counted" "added|CS-03: proposed again 2 times" "$(reproposal CS-03 web 2026-12-01 | paste -sd'|' -)"
check "one row per re-proposal" 2 "$(grep -c '^| CS-03 | ' <(sed -n '/^## Re-proposals/,$p' "$discarded_copy"))"
check "a rule that is not discarded: refused" 1 "$(reproposal CS-05 app 2026-12-01 >/dev/null 2>&1; echo $?)"
check "a malformed id: refused" 2 "$(reproposal 'CS-5; rm' app 2026-12-01 >/dev/null 2>&1; echo $?)"

echo "== list-projects.sh"
mkdir -p "$developer/web/.agent/to-manager"
printf 'Status: building (since 2026-12-01)\nCurrent task: T-02 Container Tests\n' > "$app/.agent/to-manager/status.md"
printf '# Project status\n\nStatus: waiting for review (since 2026-12-02)\nCurrent task: none\n' > "$developer/web/.agent/to-manager/status.md"
printf '# Projects\n\n## app\n\n- Status: designing\n\n## gone-project\n\n- Status: done\n' > "$toolkit/management/projects.md"
projects_output=$(bash "$scripts/list-projects.sh")
check "listed project with its status" yes "$(grep -qxF "app${tab}building${tab}T-02 Container Tests${tab}listed" <<<"$projects_output" && echo yes || echo no)"
check "unlisted project: new" yes "$(grep -qxF "web${tab}waiting for review${tab}none${tab}new" <<<"$projects_output" && echo yes || echo no)"
check "listed project that is gone: missing" yes "$(grep -qxF "gone-project${tab}missing${tab}-${tab}listed" <<<"$projects_output" && echo yes || echo no)"
check "folder without the kit: not a project" no "$(grep -q '^no-kit' <<<"$projects_output" && echo yes || echo no)"
check "dev-toolkit: not a project" no "$(grep -q '^dev-toolkit' <<<"$projects_output" && echo yes || echo no)"

echo "== pin-check.sh"
py="$developer/py"
mkdir -p "$py"
printf 'ruff==0.17.6\nrequests>=2.31  # http\nflask\n-r other.txt\n# a comment\nuvicorn[standard]==0.34.0 ; python_version > "3.10"\n' > "$py/requirements.txt"
cat > "$py/pyproject.toml" <<'EOF'
[project]
name = "py"
requires-python = ">=3.12"
authors = [{ name = "Someone" }]
classifiers = ["Programming Language :: Python"]
dependencies = [
    "httpx==0.28.1",
    "pydantic>=2",
]

[project.optional-dependencies]
dev = ["pytest==8.3.4"]
EOF
cat > "$py/Dockerfile" <<'EOF'
FROM --platform=linux/amd64 python:3.15.2-slim AS build
FROM build
FROM python:3.15-slim
FROM postgres
FROM node:22-alpine
FROM ghcr.io/x/y@sha256:abc123
FROM scratch
EOF
printf 'services:\n  db:\n    image: "postgres:17.2"\n  cache:\n    image: redis:latest\n  app:\n    image: registry.example:5000/app:1.2.3\n' > "$py/compose.yaml"
printf '{"dependencies": {"react": "^18.3.1", "lodash": "4.17.21"}, "devDependencies": {"vite": "~6.0.0"}}\n' > "$py/package.json"
pins=$(bash "$scripts/pin-check.sh" py)
pin() { grep -qxF -- "py${tab}$1" <<<"$pins" && echo yes || echo no; }
check "requirements: exact" yes "$(pin "requirements.txt${tab}ruff${tab}0.17.6${tab}exact")"
check "requirements: range" yes "$(pin "requirements.txt${tab}requests${tab}>=2.31${tab}not exact")"
check "requirements: no version" yes "$(pin "requirements.txt${tab}flask${tab}-${tab}not exact")"
check "requirements: extras and markers" yes "$(pin "requirements.txt${tab}uvicorn${tab}0.34.0${tab}exact")"
check "requirements: includes and comments skipped" 4 "$(grep "${tab}requirements.txt${tab}" <<<"$pins" | grep -vc "${tab}read$")"
check "pyproject: exact" yes "$(pin "pyproject.toml${tab}httpx${tab}0.28.1${tab}exact")"
check "pyproject: range" yes "$(pin "pyproject.toml${tab}pydantic${tab}>=2${tab}not exact")"
check "pyproject: optional dependencies" yes "$(pin "pyproject.toml${tab}pytest${tab}8.3.4${tab}exact")"
check "pyproject: other lists skipped" 3 "$(grep "${tab}pyproject.toml${tab}" <<<"$pins" | grep -vc "${tab}read$")"
check "Dockerfile: exact tag, with platform and stage" yes "$(pin "Dockerfile${tab}python${tab}3.15.2-slim${tab}exact")"
check "Dockerfile: moving tag" yes "$(pin "Dockerfile${tab}python${tab}3.15-slim${tab}not exact")"
check "Dockerfile: no tag" yes "$(pin "Dockerfile${tab}postgres${tab}-${tab}not exact")"
check "Dockerfile: major only" yes "$(pin "Dockerfile${tab}node${tab}22-alpine${tab}not exact")"
check "Dockerfile: digest is exact" yes "$(pin "Dockerfile${tab}ghcr.io/x/y${tab}sha256:abc123${tab}exact")"
check "Dockerfile: stages and scratch skipped" 5 "$(grep "${tab}Dockerfile${tab}" <<<"$pins" | grep -vc "${tab}read$")"
check "compose: quoted, two numbers counts as not exact" yes "$(pin "compose.yaml${tab}postgres${tab}17.2${tab}not exact")"
check "compose: latest" yes "$(pin "compose.yaml${tab}redis${tab}latest${tab}not exact")"
check "compose: registry port is not a tag" yes "$(pin "compose.yaml${tab}registry.example:5000/app${tab}1.2.3${tab}exact")"
check "package.json: caret range" yes "$(pin "package.json${tab}react${tab}^18.3.1${tab}not exact")"
check "package.json: exact" yes "$(pin "package.json${tab}lodash${tab}4.17.21${tab}exact")"
check "package.json: dev dependencies" yes "$(pin "package.json${tab}vite${tab}~6.0.0${tab}not exact")"

check "N13: every pin file read gets a line" yes "$(pin "requirements.txt${tab}-${tab}-${tab}read")"

echo "== pin-check.sh: more layouts (N13)"
more="$developer/more"
mkdir -p "$more/frontend" "$more/backend" "$more/svc" "$more/node_modules/x"
printf 'ruff==0.17.6 \\\n    --hash=sha256:aaa \\\n    --hash=sha256:bbb\nhttpx==0.28.1 --hash=sha256:ccc\n' > "$more/requirements.txt"
cat > "$more/pyproject.toml" <<'EOF'
[tool.poetry.dependencies]
python = "^3.12"
flask = "*"
requests = "2.32.3"
pydantic = { version = "2.9.2", extras = ["email"] }

[tool.poetry.group.dev.dependencies]
pytest = "^8.3"
EOF
cat > "$more/Dockerfile" <<'EOF'
FROM python:3.15.2-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl=8.5.0-2 \
    git \
 && pip install --no-cache-dir flask uvicorn==0.34.0
RUN apk add --no-cache tini=0.19.0-r3
EOF
printf '{"dependencies": {"react": "18.3.1"}}\n' > "$more/frontend/package.json"
printf '{"dependencies": {"left-pad": "*"}}\n' > "$more/node_modules/x/package.json"
cat > "$more/backend/pom.xml" <<'EOF'
<project>
  <properties>
    <spring.version>3.4.1</spring.version>
  </properties>
  <parent>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-parent</artifactId>
    <version>${spring.version}</version>
  </parent>
  <dependencies>
    <dependency>
      <groupId>org.springframework.boot</groupId>
      <artifactId>spring-boot-starter-web</artifactId>
    </dependency>
    <dependency>
      <groupId>com.example</groupId>
      <artifactId>lib</artifactId>
      <version>1.0-SNAPSHOT</version>
    </dependency>
    <dependency>
      <groupId>com.example</groupId>
      <artifactId>ranged</artifactId>
      <version>[1.0,2.0)</version>
    </dependency>
  </dependencies>
</project>
EOF
cat > "$more/svc/build.gradle.kts" <<'EOF'
plugins {
    id("org.springframework.boot") version "3.4.1"
}
dependencies {
    implementation("org.springframework.boot:spring-boot-starter-web")
    implementation("com.google.guava:guava:33.3.1-jre")
    testImplementation("junit:junit:4.+")
}
EOF
printf 'module x\n' > "$more/svc/go.mod"
pins=$(bash "$scripts/pin-check.sh" more 2>&1)
mpin() { grep -qxF -- "more${tab}$1" <<<"$pins" && echo yes || echo no; }
check "N13: hash-pinned line is exact" yes "$(mpin "requirements.txt${tab}ruff${tab}0.17.6${tab}exact")"
check "N13: hash on the same line is exact" yes "$(mpin "requirements.txt${tab}httpx${tab}0.28.1${tab}exact")"
check "N13: no hash line counted as an item" 2 "$(grep "${tab}requirements.txt${tab}" <<<"$pins" | grep -vc "${tab}read$")"
check "N13: poetry star is not exact" yes "$(mpin "pyproject.toml${tab}flask${tab}*${tab}not exact")"
check "N13: poetry caret is not exact" yes "$(mpin "pyproject.toml${tab}python${tab}^3.12${tab}not exact")"
check "N13: poetry exact" yes "$(mpin "pyproject.toml${tab}requests${tab}2.32.3${tab}exact")"
check "N13: poetry table form" yes "$(mpin "pyproject.toml${tab}pydantic${tab}2.9.2${tab}exact")"
check "N13: poetry group" yes "$(mpin "pyproject.toml${tab}pytest${tab}^8.3${tab}not exact")"
check "N13: Dockerfile apt-get with version" yes "$(mpin "Dockerfile${tab}curl${tab}8.5.0-2${tab}exact")"
check "N13: Dockerfile apt-get without version" yes "$(mpin "Dockerfile${tab}git${tab}-${tab}not exact")"
check "N13: Dockerfile pip without version" yes "$(mpin "Dockerfile${tab}flask${tab}-${tab}not exact")"
check "N13: Dockerfile pip exact" yes "$(mpin "Dockerfile${tab}uvicorn${tab}0.34.0${tab}exact")"
check "N13: Dockerfile apk with version" yes "$(mpin "Dockerfile${tab}tini${tab}0.19.0-r3${tab}exact")"
check "N13: Dockerfile apt-get update is not a package" no "$(grep -q "${tab}update${tab}" <<<"$pins" && echo yes || echo no)"
check "N13: package.json one folder down" yes "$(mpin "frontend/package.json${tab}react${tab}18.3.1${tab}exact")"
check "N13: node_modules is skipped" no "$(grep -q left-pad <<<"$pins" && echo yes || echo no)"
check "N13: pom parent through a property" yes "$(mpin "backend/pom.xml${tab}org.springframework.boot:spring-boot-starter-parent${tab}3.4.1${tab}exact")"
check "N13: pom dependency from the parent is managed" yes "$(mpin "backend/pom.xml${tab}org.springframework.boot:spring-boot-starter-web${tab}-${tab}managed")"
check "N13: pom snapshot is not exact" yes "$(mpin "backend/pom.xml${tab}com.example:lib${tab}1.0-SNAPSHOT${tab}not exact")"
check "N13: pom range is not exact" yes "$(mpin "backend/pom.xml${tab}com.example:ranged${tab}[1.0,2.0)${tab}not exact")"
check "N13: gradle exact" yes "$(mpin "svc/build.gradle.kts${tab}com.google.guava:guava${tab}33.3.1-jre${tab}exact")"
check "N13: gradle dynamic version" yes "$(mpin "svc/build.gradle.kts${tab}junit:junit${tab}4.+${tab}not exact")"
check "N13: gradle managed" yes "$(mpin "svc/build.gradle.kts${tab}org.springframework.boot:spring-boot-starter-web${tab}-${tab}managed")"
check "N13: gradle plugin" yes "$(mpin "svc/build.gradle.kts${tab}org.springframework.boot${tab}3.4.1${tab}exact")"
check "N13: an unread pin file is listed" yes "$(mpin "svc/go.mod${tab}-${tab}-${tab}not read")"
check "N13: no errors" "" "$(bash "$scripts/pin-check.sh" more 2>&1 >/dev/null)"

echo "== release-lookup.sh"
fixtures="$sandbox/fixtures"
mkdir -p "$fixtures"
echo '{"info": {"version": "0.17.6"}, "releases": {"0.17.6": [{"upload_time_iso_8601": "2026-11-19T10:00:00.000Z"}]}}' > "$fixtures/pypi-ruff.json"
echo '{"dist-tags": {"latest": "19.1.0"}, "time": {"19.1.0": "2026-10-01T08:00:00.000Z"}}' > "$fixtures/npm-react.json"
echo '{"dist-tags": {"latest": "24.0.1"}, "time": {"24.0.1": "2026-11-02T08:00:00.000Z"}}' > "$fixtures/npm-_types_node.json"
echo '{"tag_name": "v0.17.6", "published_at": "2026-11-19T12:00:00Z", "prerelease": false, "draft": false}' > "$fixtures/github-astral-sh_ruff.json"
echo '{"tag_name": "v1.0.0-rc1", "published_at": "2026-11-19T12:00:00Z", "prerelease": true, "draft": false}' > "$fixtures/github-x_beta.json"
lookup() { RELEASE_LOOKUP_FIXTURES="$fixtures" bash "$scripts/release-lookup.sh" "$@"; }
check "pypi: version and date" "0.17.6${tab}2026-11-19" "$(lookup pypi ruff)"
check "npm: version and date" "19.1.0${tab}2026-10-01" "$(lookup npm react)"
check "npm: scoped package" "24.0.1${tab}2026-11-02" "$(lookup npm @types/node)"
check "github: release, v dropped" "0.17.6${tab}2026-11-19" "$(lookup github astral-sh/ruff)"
check "github: prerelease is not stable" "not found" "$(lookup github x/beta | cut -d: -f1)"
check "unknown package: not found" "not found" "$(lookup pypi nothing-here | cut -d: -f1)"
check "not found exits 1" 1 "$(lookup pypi nothing-here >/dev/null; echo $?)"
check "unknown registry: not found" "not found" "$(lookup dockerhub python | cut -d: -f1)"

echo "== release-lookup.sh: base images and runtimes (Z5)"
real_fixtures="$(cd "$(dirname "$0")" && pwd)/fixtures/release-lookup"
real_lookup() { RELEASE_LOOKUP_FIXTURES="$real_fixtures" bash "$scripts/release-lookup.sh" "$@"; }
check "endoflife: newest cycle" "3.15.2${tab}2026-10-25" "$(real_lookup endoflife python)"
check "endoflife: latest patch of a cycle" "3.14.10${tab}2026-10-25" "$(real_lookup endoflife python 3.14)"
check "endoflife: unknown cycle" "not found" "$(real_lookup endoflife python 0.9 | cut -d: -f1)"
check "docker: newest version tag, pre-release skipped" "3.15.2${tab}2026-12-02" "$(real_lookup docker python)"
check "docker: with a variant" "3.15.2${tab}2026-11-27" "$(real_lookup docker python slim)"
check "docker: unknown variant" "not found" "$(real_lookup docker python nothing | cut -d: -f1)"
check "docker: odd variant refused" "not found" "$(real_lookup docker python '../x' | cut -d: -f1)"
check "docker: no errors" "" "$(real_lookup docker python slim 2>&1 >/dev/null)"
check "odd package name: not found" "not found" "$(lookup pypi '../../etc' | cut -d: -f1)"

echo
echo "Passed: $passed  Failed: $failed"
[ "$failed" -eq 0 ]
